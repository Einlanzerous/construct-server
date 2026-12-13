import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";
import { checkSecretScope } from "../src/check-secret-scope.ts";
import { read, WORKFLOW_PATH } from "../src/workflow.ts";

const workflow = read(WORKFLOW_PATH);
const scratch = mkdtempSync(join(tmpdir(), "secret-scope-"));
after(() => rmSync(scratch, { recursive: true, force: true }));

/** A copy of the workflow with one edit. Fails if the anchor has moved. */
function mutate(anchor: string, replacement: string): string {
  assert.equal(workflow.split(anchor).length, 2, `anchor must occur once: ${anchor}`);
  return workflow.replace(anchor, () => replacement);
}

const SECRET = "CF_ACCESS_CLIENT_SECRET: ${{ secrets.cf_access_client_secret }}";

function runCli(source: string): { status: number | null; stderr: string } {
  const path = join(scratch, "workflow.yml");
  writeFileSync(path, source);
  const cli = fileURLToPath(new URL("../src/check-secret-scope.ts", import.meta.url));
  return spawnSync(process.execPath, [cli, path], { encoding: "utf8" });
}

test("the workflow as committed passes", () => {
  assert.deepEqual(checkSecretScope(workflow), []);
  assert.equal(runCli(workflow).status, 0);
});

test("a CF secret in job-level env fails", () => {
  const anchor = "      SCOPE_DIR: .review-scope\n";
  const fixture = mutate(anchor, `${anchor}      ${SECRET}\n`);
  const result = runCli(fixture);
  assert.equal(result.status, 1);
  assert.match(result.stderr, /^jobs\.review\.env\.CF_ACCESS_CLIENT_SECRET: /m);
});

test("a CF secret in the triage job fails", () => {
  const anchor = "      - name: Resolve the pull request\n        id: pr\n        env:\n";
  const fixture = mutate(anchor, `${anchor}          ${SECRET}\n`);
  const result = runCli(fixture);
  assert.equal(result.status, 1);
  assert.match(result.stderr, /^jobs\.triage\.steps\.\d+\.env\.CF_ACCESS_CLIENT_SECRET: /m);
});

const others: [string, string, string, RegExp][] = [
  [
    "at workflow level under another name",
    '  REVIEWER_LOGIN: "github-actions[bot]"\n',
    '  REVIEWER_LOGIN: "github-actions[bot]"\n  OTHER: ${{ secrets.CF_Access_Client_Id }}\n',
    /^env\.OTHER: /,
  ],
  [
    "in another step of the review job",
    "      - name: Count reviews before\n        id: before\n        env:\n",
    `      - name: Count reviews before\n        id: before\n        env:\n          ${SECRET}\n`,
    /^jobs\.review\.steps\.\d+\.env\.CF_ACCESS_CLIENT_SECRET: /,
  ],
  [
    "through the whole secrets context",
    "      SCOPE_DIR: .review-scope\n",
    "      SCOPE_DIR: .review-scope\n      ALL: ${{ toJSON(secrets) }}\n",
    /as a whole/,
  ],
  [
    "handed to later steps from an allowed one",
    '          echo "key=$KEY" >> "$GITHUB_OUTPUT"\n',
    '          echo "key=$KEY" >> "$GITHUB_OUTPUT"\n          echo "X=$CF_ACCESS_CLIENT_SECRET" >> "$GITHUB_ENV"\n',
    /^jobs\.review\.steps\.\d+\.run: /,
  ],
];

for (const [name, anchor, replacement, expected] of others) {
  test(`a CF secret ${name} fails`, () => {
    const problems = checkSecretScope(mutate(anchor, replacement));
    assert.equal(problems.length, 1, problems.join("\n"));
    assert.match(problems[0]!, expected);
  });
}

test("a step that drops the runner.environment gate fails", () => {
  const gate = "CF_ACCESS_CLIENT_ID: ${{ runner.environment == 'github-hosted' && secrets.cf_access_client_id || '' }}";
  const fixture = workflow.replace(gate, "CF_ACCESS_CLIENT_ID: ${{ secrets.cf_access_client_id }}");
  assert.notEqual(fixture, workflow);
  const problems = checkSecretScope(fixture);
  assert.equal(problems.length, 1, problems.join("\n"));
  assert.match(problems[0]!, /^step "ticket": env\.CF_ACCESS_CLIENT_ID must be exactly/);
});
