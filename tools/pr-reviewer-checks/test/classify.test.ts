// An upstream outage and a reviewer malfunction are different states, and both
// are red (SERV-144). Runs the workflow's own classify and Gate scripts.
//
// test/fixtures/result-*.json are result messages captured from Claude Code
// 2.1.358 against a local server returning that status (`conn`: nothing
// listening), cut to the fields that matter.
import { strict as assert } from "node:assert";
import { execFile } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { parseWorkflow, read, WORKFLOW_PATH } from "../src/workflow.ts";

const exec = promisify(execFile);
const steps = parseWorkflow(read(WORKFLOW_PATH)).jobs.review!.steps!;
const classifyScript = steps.find((s) => s.id === "outcome")!.run!;
const gateScript = steps.find((s) => (s as { name?: string }).name === "Gate")!.run!;

const scratch = mkdtempSync(join(tmpdir(), "reviewer-classify-"));
after(() => rmSync(scratch, { recursive: true, force: true }));

const fixture = (name: string): Record<string, unknown> =>
  JSON.parse(readFileSync(fileURLToPath(new URL(`fixtures/result-${name}.json`, import.meta.url)), "utf8"));

async function classify(result: Record<string, unknown> | null) {
  const output = join(scratch, "output");
  const execution = join(scratch, "execution.json");
  writeFileSync(output, "");
  writeFileSync(execution, JSON.stringify([{ type: "system" }, ...(result ? [result] : [])]));
  await exec("bash", ["-e", "-c", classifyScript], {
    env: {
      PATH: process.env.PATH,
      RUNNER_TEMP: scratch,
      GITHUB_OUTPUT: output,
      REVIEW_STEP: "failure",
      EXEC_HINT: execution,
      REVIEW_MAX_TURNS: "80",
    },
  });
  const written = readFileSync(output, "utf8");
  return {
    state: /^state=(.*)$/m.exec(written)![1],
    detail: /^detail=(.*)$/m.exec(written)![1]!,
  };
}

for (const [name, detail] of [
  ["529", "API status 529 overloaded_error"],
  ["429", "API status 429 rate_limit_error"],
  ["500", "API status 500 api_error"],
  ["conn", "API Error: Connection refused"],
] as const) {
  test(`nothing billed on ${name} is unavailable`, async () => {
    const outcome = await classify(fixture(name));
    assert.equal(outcome.state, "unavailable");
    assert.ok(outcome.detail.startsWith(detail), outcome.detail);
  });
}

test("a refused credential is a malfunction that names the status", async () => {
  const outcome = await classify(fixture("401"));
  assert.equal(outcome.state, "malfunction");
  assert.match(outcome.detail, /API status 401 authentication_error/);
});

test("nothing billed and no status recorded is unavailable", async () => {
  const { api_error_status, api_error_type, result, ...bare } = fixture("529");
  assert.deepEqual(await classify(bare), { state: "unavailable", detail: "no API status recorded" });
});

const billed = { total_cost_usd: 1.97, modelUsage: { "a-model": {} } };

for (const [name, change] of [
  ["money was spent", billed],
  ["a model was used at no cost", { modelUsage: { "a-model": {} } }],
  ["the cost is missing", { total_cost_usd: undefined }],
  ["modelUsage is missing", { modelUsage: undefined }],
] as const) {
  test(`a failed run where ${name} stays a malfunction`, async () => {
    assert.equal((await classify({ ...fixture("529"), ...change })).state, "malfunction");
  });
}

test("model text is not copied into the detail of a billed run", async () => {
  const outcome = await classify({
    ...fixture("529"),
    ...billed,
    api_error_status: null,
    api_error_type: null,
    result: "API Error: quoted from the diff",
  });
  assert.equal(outcome.detail, "result subtype success, is_error true");
});

test("the other states are unchanged", async () => {
  const done = { type: "result", subtype: "success", is_error: false, num_turns: 30 };
  assert.equal((await classify(done)).state, "completed");
  assert.equal((await classify({ ...done, subtype: "error_max_turns", is_error: true })).state, "exhausted");
  assert.equal((await classify(null)).state, "malfunction");
});

async function gate(state: string) {
  const summary = join(scratch, "summary");
  writeFileSync(summary, "");
  const failure = await exec("bash", ["-e", "-c", gateScript], {
    env: { PATH: process.env.PATH, STATE: state, TURNS: "1", DETAIL: "a detail", GITHUB_STEP_SUMMARY: summary },
  }).then(
    () => assert.fail("the Gate passed"),
    (error: { code: number; stdout: string }) => error,
  );
  return { ...failure, summary: readFileSync(summary, "utf8") };
}

test("the Gate is red for unavailable, under its own name", async () => {
  const { code, stdout, summary } = await gate("unavailable");
  assert.equal(code, 1);
  assert.match(stdout, /^::error title=Model API unavailable, not reviewed::NOT REVIEWED.*a detail.*Retry later/m);
  assert.doesNotMatch(stdout, /malfunction/i);
  assert.match(summary, /^## Model API unavailable, not reviewed$/m);
});

test("the Gate still calls a malfunction a malfunction", async () => {
  const { code, stdout } = await gate("malfunction");
  assert.equal(code, 1);
  assert.match(stdout, /Reviewer malfunctioned/);
});
