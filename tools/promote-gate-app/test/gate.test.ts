import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  APP_GATED,
  checkGate,
  environmentFor,
  PROMOTE,
  REVIEWED,
  requireEnvironment,
  ROLLBACK,
  SWITCHYARD_APP_ID,
  type Read,
} from "../src/gate.ts";

const workflow = readFileSync(
  new URL("../../../.github/workflows/promote.yml", import.meta.url),
  "utf8",
);

/** promote.yml's own `service` choice list, so a service added there is covered here. */
function choices(): string[] {
  const block = /^ {6}service:\n(?: {8}.*\n)*? {8}options:\n((?: {10}- .*\n)+)/m.exec(workflow);
  assert.ok(block?.[1], "promote.yml's service list was not found");
  return block[1]
    .trim()
    .split("\n")
    .map((line) => line.trim().slice(2));
}

const read = (body: unknown): Read => ({ ok: true, body });
const rules = (...types: string[]) => read({ protection_rules: types.map((type) => ({ type })) });
const custom = (...list: { id: number; enabled: boolean }[]) =>
  read({
    total_count: list.length,
    custom_deployment_protection_rules: list.map(({ id, enabled }) => ({
      id: 1,
      enabled,
      app: { id, slug: `app-${id}` },
    })),
  });
const unread: Read = { ok: false, reason: "HTTP 403" };
const missing: Read = { ok: false, reason: "HTTP 404" };
const appOn = custom({ id: SWITCHYARD_APP_ID, enabled: true });

test("every service in promote.yml routes by kind", () => {
  const services = choices();
  assert.ok(services.length >= 25);
  for (const service of services) {
    assert.equal(environmentFor("rollback", service), ROLLBACK, service);
    const expected = service === "lyceum" || service === "switchyard" ? PROMOTE : REVIEWED;
    assert.equal(environmentFor("promote", service), expected, service);
  }
  for (const service of APP_GATED) assert.ok(services.includes(service), service);
});

test("an unknown kind or an empty service has no environment", () => {
  assert.throws(() => environmentFor("", "lyceum"), /kind must be/);
  assert.throws(() => environmentFor("deploy", "lyceum"), /kind must be/);
  assert.throws(() => environmentFor("rollback", ""), /no service/);
});

test("the job's environment must be the one its inputs call for", () => {
  assert.equal(requireEnvironment(PROMOTE, "promote", "lyceum"), PROMOTE);
  assert.throws(() => requireEnvironment("", "promote", "lyceum"), /no environment name/);
  assert.throws(() => requireEnvironment("production", "promote", "lyceum"), /needs/);
  assert.throws(() => requireEnvironment(ROLLBACK, "promote", "lyceum"), /needs/);
  assert.throws(() => requireEnvironment(PROMOTE, "promote", "purser"), /needs/);
});

test("production-promote passes on a reviewer, the App rule, or both", () => {
  const reviewer = checkGate(PROMOTE, rules("required_reviewers", "branch_policy"), custom());
  assert.equal(reviewer.problem, null);
  assert.equal(reviewer.satisfiedBy, "a required reviewer");

  const app = checkGate(PROMOTE, rules("branch_policy"), appOn);
  assert.equal(app.problem, null);
  assert.equal(app.satisfiedBy, "Switchyard's App rule");

  const both = checkGate(PROMOTE, rules("required_reviewers"), appOn);
  assert.equal(both.satisfiedBy, "a required reviewer and Switchyard's App rule");
});

test("a reviewer is enough when the custom rules cannot be read, and the failure is reported", () => {
  const result = checkGate(PROMOTE, rules("required_reviewers"), unread);
  assert.equal(result.problem, null);
  assert.equal(result.customRulesUnread, "HTTP 403");
});

const refused: [string, Read, Read][] = [
  ["no rules", rules(), custom()],
  ["only a branch policy", rules("branch_policy"), custom()],
  ["the App rule disabled", rules("branch_policy"), custom({ id: SWITCHYARD_APP_ID, enabled: false })],
  ["another App's rule", rules("branch_policy"), custom({ id: 99, enabled: true })],
  ["a missing environment", missing, appOn],
  ["an unreadable environment body", read({}), appOn],
  ["custom rules that cannot be read", rules("branch_policy"), unread],
  ["custom rules of an unexpected shape", rules("branch_policy"), read({ rules: [] })],
];
for (const [name, environment, customRules] of refused) {
  test(`production-promote fails on ${name}`, () => {
    const result = checkGate(PROMOTE, environment, customRules);
    assert.notEqual(result.problem, null);
    assert.equal(result.satisfiedBy, null);
  });
}

for (const environment of [REVIEWED, ROLLBACK] as const) {
  test(`${environment} needs a reviewer; the App rule does not count`, () => {
    assert.equal(checkGate(environment, rules("required_reviewers"), custom()).problem, null);
    assert.notEqual(checkGate(environment, rules("branch_policy"), appOn).problem, null);
    assert.notEqual(checkGate(environment, missing, custom()).problem, null);
  });
}

test("promote.yml takes the environment from the route job and names none itself", () => {
  const code = workflow.replace(/^\s*#.*$/gm, "");
  assert.match(code, /environment: \$\{\{ needs\.route\.outputs\.environment \}\}/);
  assert.doesNotMatch(code, /production-(promote|reviewed|rollback)/);
});
