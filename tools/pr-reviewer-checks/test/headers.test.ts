// Runs the reviewer's own Switchyard calls against a local server and looks at
// what arrived. A self-hosted run sends no Cloudflare Access header, and an e2e
// run cannot see the wire.
//
// How the calls are extracted:
//   workflow  the `run:` script of the step with id `ticket`, run whole, with a
//             stub `gh` on PATH that supplies the PR title and branch;
//   prompt    every ```bash fence of review-prompt.md that contains `curl`, run
//             as written.
import { strict as assert } from "node:assert";
import { execFile } from "node:child_process";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer, type IncomingHttpHeaders } from "node:http";
import type { AddressInfo } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, beforeEach, test } from "node:test";
import { promisify } from "node:util";
import { SWITCHYARD_STEPS } from "../src/check-secret-scope.ts";
import { parseWorkflow, PROMPT_PATH, read, WORKFLOW_PATH } from "../src/workflow.ts";

const exec = promisify(execFile);
const workflow = parseWorkflow(read(WORKFLOW_PATH));
const prompt = read(PROMPT_PATH);

const CURL = /\bcurl -/g;
// Comment lines inside a script mention curl too.
const code = (script: string) => script.replace(/^\s*#.*$/gm, "");
const reviewSteps = workflow.jobs.review!.steps!;
const step = (id: string) => reviewSteps.find((s) => s.id === id)!;
const promptBlocks = [...prompt.matchAll(/^```bash\n([\s\S]*?)^```$/gm)]
  .map((match) => match[1]!)
  .filter((block) => block.includes("curl"));

interface Seen {
  method: string;
  url: string;
  headers: IncomingHttpHeaders;
  body: string;
}

const seen: Seen[] = [];
const server = createServer((request, response) => {
  let body = "";
  request.on("data", (chunk) => (body += chunk));
  request.on("end", () => {
    seen.push({ method: request.method!, url: request.url!, headers: request.headers, body });
    response.writeHead(200, { "content-type": "application/json" }).end("{}");
  });
});

const scratch = mkdtempSync(join(tmpdir(), "reviewer-headers-"));
let url = "";

before(async () => {
  writeFileSync(
    join(scratch, "gh"),
    '#!/bin/sh\ncase "$*" in\n  *"--json title"*) echo "fix: a change (SERV-1)" ;;\n  *) echo "a-branch" ;;\nesac\n',
  );
  chmodSync(join(scratch, "gh"), 0o755);
  writeFileSync(join(scratch, "ticket-comment.md"), "a follow-up\n");
  await new Promise<void>((done) => server.listen(0, "127.0.0.1", done));
  url = `http://localhost:${(server.address() as AddressInfo).port}`;
});
beforeEach(() => (seen.length = 0));
after(() => {
  server.close();
  rmSync(scratch, { recursive: true, force: true });
});

// A clean environment: no proxy, no ~/.curlrc, nothing inherited from the host.
const bash = (script: string, env: Record<string, string>) =>
  exec("bash", ["-e", "-c", script], {
    env: {
      PATH: `${scratch}:${process.env.PATH}`,
      HOME: scratch,
      RUNNER_TEMP: scratch,
      GITHUB_OUTPUT: join(scratch, "output"),
      PR_NUMBER: "1",
      TICKET_KEY: "SERV-1",
      SCOPE_DIR: join(scratch, "scope"),
      RUNNER_MODE: "self-hosted",
      SWITCHYARD_URL: url,
      SWITCHYARD_TOKEN: "placeholder",
      ...env,
    },
  });

const set = { CF_ACCESS_CLIENT_ID: "example-id", CF_ACCESS_CLIENT_SECRET: "example-value" };
const empty = { CF_ACCESS_CLIENT_ID: "", CF_ACCESS_CLIENT_SECRET: "" };

function assertHeaders(request: Seen, expected: boolean): void {
  assert.equal(request.headers.authorization, "Bearer placeholder");
  if (expected) {
    assert.equal(request.headers["cf-access-client-id"], "example-id");
    assert.equal(request.headers["cf-access-client-secret"], "example-value");
  } else {
    assert.deepEqual(
      Object.keys(request.headers).filter((name) => name.startsWith("cf-access")),
      [],
    );
  }
}

test("these are all the Switchyard calls there are", () => {
  const callers = Object.entries(workflow.jobs).flatMap(([job, { steps }]) =>
    (steps ?? [])
      .filter((s) => s.run?.includes("SWITCHYARD_URL") && s.run.match(CURL))
      .map((s) => `${job}.${s.id}`),
  );
  assert.deepEqual(callers, ["review.ticket"]);
  assert.equal(code(step("ticket").run!).match(CURL)!.length, 1);
  assert.equal(promptBlocks.length, 2);
  assert.equal(prompt.match(CURL)!.length, 2);
});

test("the prompt runs with the same Switchyard environment as the ticket step", () => {
  const [ticket, review] = SWITCHYARD_STEPS.map((id) => step(id).env!);
  for (const name of ["SWITCHYARD_URL", "SWITCHYARD_TOKEN", "CF_ACCESS_CLIENT_ID", "CF_ACCESS_CLIENT_SECRET"]) {
    assert.ok(ticket![name], name);
    assert.equal(review![name], ticket![name], name);
  }
});

for (const [name, env, expected] of [
  ["set", set, true],
  ["empty", empty, false],
] as const) {
  test(`workflow ticket fetch, CF variables ${name}`, async () => {
    const script = step("ticket").run!;
    assert.doesNotMatch(script, /\$\{\{/, "the script must take its values from env");
    const { stdout } = await bash(script, env);
    assert.equal(seen.length, 1);
    assert.equal(seen[0]!.url, "/v1/tickets/SERV-1");
    assertHeaders(seen[0]!, expected);
    assert.match(stdout, /^::notice::reviewer mode: self-hosted; Switchyard path: localhost$/m);
  });
}

// `unset` is a caller pinned to an older workflow, which reads this prompt from
// `main` and defines neither variable.
for (const [name, env, expected] of [
  ["set", set, true],
  ["empty", empty, false],
  ["unset", {}, false],
] as const) {
  test(`prompt curl calls, CF variables ${name}`, async () => {
    for (const block of promptBlocks) await bash(block, env);
    assert.deepEqual(
      seen.map((r) => `${r.method} ${r.url}`),
      ["GET /v1/tickets/SERV-1", "POST /v1/tickets/SERV-1/comments"],
    );
    for (const request of seen) assertHeaders(request, expected);
    assert.equal(JSON.parse(seen[1]!.body).body, "a follow-up");
    assert.equal(seen[1]!.headers["content-type"], "application/json");
  });
}
