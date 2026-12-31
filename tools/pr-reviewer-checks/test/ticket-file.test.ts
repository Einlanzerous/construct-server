// The linked ticket reaches the reviewer as a file and by name in its prompt,
// not only as a variable it has to think of reading (SERV-256). Runs the
// workflow's own `run:` scripts, with a stub `gh` and a local Switchyard.
import { strict as assert } from "node:assert";
import { execFile } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, beforeEach, test } from "node:test";
import { promisify } from "node:util";
import { parseWorkflow, read, WORKFLOW_PATH } from "../src/workflow.ts";

const exec = promisify(execFile);
const steps = parseWorkflow(read(WORKFLOW_PATH)).jobs.review!.steps!;
const script = (id: string) => steps.find((s) => s.id === id)!.run!;

// The fields of `GET /v1/tickets/{key}` the step renders.
const ticket = {
  title: "A change",
  status: { display_name: "In Progress" },
  description: "## Done when\n\n- it works",
  comments: [{ author: { name: "someone" }, created_at: "2026-01-01", body: "a ruling" }],
};

let reply = { status: 200, body: JSON.stringify(ticket) };
const server = createServer((_, response) => {
  response.writeHead(reply.status, { "content-type": "application/json" }).end(reply.body);
});

const scratch = mkdtempSync(join(tmpdir(), "reviewer-ticket-"));
const scope = join(scratch, ".review-scope");
const file = join(scope, "ticket.md");
let url = "";

before(async () => {
  writeFileSync(
    join(scratch, "gh"),
    '#!/bin/sh\ncase "$*" in\n  *"--json title"*) echo "$STUB_TITLE" ;;\n  *) echo "a-branch" ;;\nesac\n',
  );
  chmodSync(join(scratch, "gh"), 0o755);
  writeFileSync(join(scratch, "review-prompt.md"), "the procedure\n");
  await new Promise<void>((done) => server.listen(0, "127.0.0.1", done));
  url = `http://localhost:${(server.address() as AddressInfo).port}`;
});
beforeEach(() => {
  reply = { status: 200, body: JSON.stringify(ticket) };
  rmSync(scope, { recursive: true, force: true });
  rmSync(join(scratch, "ticket.json"), { force: true });
});
after(() => {
  server.close();
  rmSync(scratch, { recursive: true, force: true });
});

/** Runs both steps as the job does and returns the assembled prompt. */
async function run(title = "fix: a change (SERV-1)") {
  const output = join(scratch, "output");
  const bash = async (id: string, env: Record<string, string>) => {
    writeFileSync(output, "");
    const { stdout } = await exec("bash", ["-e", "-c", script(id)], {
      env: {
        PATH: `${scratch}:${process.env.PATH}`,
        HOME: scratch,
        RUNNER_TEMP: scratch,
        GITHUB_OUTPUT: output,
        GITHUB_REPOSITORY: "example/repo",
        SCOPE_DIR: scope,
        PR_NUMBER: "1",
        ...env,
      },
    });
    return { stdout, output: readFileSync(output, "utf8") };
  };
  const resolved = await bash("ticket", {
    STUB_TITLE: title,
    RUNNER_MODE: "self-hosted",
    SWITCHYARD_URL: url,
    SWITCHYARD_TOKEN: "placeholder",
    CF_ACCESS_CLIENT_ID: "",
    CF_ACCESS_CLIENT_SECRET: "",
  });
  const key = /^key=(.*)$/m.exec(resolved.output)![1]!;
  const prompt = await bash("prompt", { TICKET_KEY: key, REVIEW_MARKER: "<!-- marker -->" });
  return { log: resolved.stdout, key, prompt: prompt.output };
}

test("a resolved ticket is saved and named in the prompt", async () => {
  const { prompt } = await run();
  const saved = readFileSync(file, "utf8");
  assert.match(saved, /^# SERV-1: A change$/m);
  assert.match(saved, /^- it works$/m);
  assert.match(saved, /^### someone, 2026-01-01\n\na ruling$/m);
  assert.ok(prompt.includes(`The linked ticket is \`SERV-1\`, saved to \`${file}\`.`), prompt);
});

for (const [name, status, body] of [
  ["a refused fetch", 401, "{}"],
  ["a body that is not a ticket", 200, "<html></html>"],
] as const) {
  test(`${name} keeps the key and writes no file`, async () => {
    reply = { status, body };
    const { key, prompt } = await run();
    assert.equal(key, "SERV-1");
    assert.equal(existsSync(file), false);
    assert.match(prompt, /The linked ticket is `SERV-1`\. It was not saved to a file/);
  });
}

for (const [name, title, status] of [
  ["no key", "fix: a change", 200],
  ["a key that does not exist", "fix: a change (SERV-9999)", 404],
  ["a refused fetch", "fix: a change (SERV-1)", 500],
] as const) {
  test(`a ticket.md the PR committed is removed: ${name}`, async () => {
    reply = { status, body: "{}" };
    mkdirSync(scope, { recursive: true });
    writeFileSync(file, "# not the ticket\n");
    const { prompt } = await run(title);
    assert.equal(existsSync(file), false);
    if (status !== 500) assert.match(prompt, /No Switchyard ticket is linked/);
  });
}
