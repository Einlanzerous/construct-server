// Which GitHub Environment a promote.yml run must wait on, and whether that environment
// really has the protection it is meant to have (SERV-197). Pure rules; promote.ts runs them.

/**
 * Switchyard's GitHub App (zero-gravity-ind-promote-bot). A literal on purpose: the gate must
 * not read the deployed .env, and a wrong id fails closed. The vault also holds it, as
 * GITHUB_APP_ID. If the App is ever recreated, change it here in a PR; until that merges,
 * a required reviewer on production-promote satisfies the gate.
 */
export const SWITCHYARD_APP_ID = 6034353;

export const PROMOTE = "production-promote";
export const REVIEWED = "production-reviewed";
export const ROLLBACK = "production-rollback";
export type PromoteEnvironment = typeof PROMOTE | typeof REVIEWED | typeof ROLLBACK;

/**
 * The services Switchyard's gate page can request, so the only ones that may gate on its App.
 * It needs a dev tier that reports a version; SWY-598 is about the rest.
 */
export const APP_GATED: ReadonlySet<string> = new Set(["lyceum", "switchyard"]);

export function environmentFor(kind: string, service: string): PromoteEnvironment {
  if (service === "") throw new Error("no service given");
  if (kind === "rollback") return ROLLBACK;
  if (kind === "promote") return APP_GATED.has(service) ? PROMOTE : REVIEWED;
  throw new Error(`kind must be promote or rollback, got '${kind}'`);
}

/** The job's environment, checked against what this run's inputs call for. */
export function requireEnvironment(name: string, kind: string, service: string): PromoteEnvironment {
  const expected = environmentFor(kind, service);
  if (name === "") throw new Error(`the job has no environment name; expected '${expected}'`);
  if (name !== expected) {
    throw new Error(`the job ran in environment '${name}', but this run needs '${expected}'`);
  }
  return expected;
}

/** A GitHub API answer: the parsed body, or why it could not be read. */
export type Read = { ok: true; body: unknown } | { ok: false; reason: string };

export type GateResult = {
  /** The rule that satisfied the gate; null when nothing did. */
  satisfiedBy: string | null;
  /** What was found, for the log. */
  seen: string[];
  /** Why the custom rules could not be read, if they could not. */
  customRulesUnread: string | null;
  /** Why the gate failed; null when it passed. */
  problem: string | null;
};

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null;

function listAt(body: unknown, key: string): Record<string, unknown>[] | null {
  if (!isObject(body)) return null;
  const list = body[key];
  return Array.isArray(list) && list.every(isObject) ? list : null;
}

/**
 * Fails closed: anything missing, disabled, unexpected or unreadable is no gate. Only
 * production-promote accepts the App; the other two need a required reviewer.
 */
export function checkGate(
  environment: PromoteEnvironment,
  environmentRead: Read,
  customRulesRead: Read,
): GateResult {
  const result: GateResult = {
    satisfiedBy: null,
    seen: [],
    customRulesUnread: null,
    problem: null,
  };

  const custom = customRulesRead.ok
    ? listAt(customRulesRead.body, "custom_deployment_protection_rules")
    : null;
  if (!customRulesRead.ok) result.customRulesUnread = customRulesRead.reason;
  else if (custom === null) result.customRulesUnread = "unexpected response shape";

  if (!environmentRead.ok) {
    result.problem = `cannot read the '${environment}' environment: ${environmentRead.reason}`;
    return result;
  }
  const rules = listAt(environmentRead.body, "protection_rules");
  if (rules === null) {
    result.problem = `cannot read the '${environment}' environment: unexpected response shape`;
    return result;
  }

  for (const rule of rules) result.seen.push(String(rule.type));
  let appRuleOn = false;
  for (const rule of custom ?? []) {
    const app = isObject(rule.app) ? rule.app : {};
    const on = rule.enabled === true;
    result.seen.push(`app ${String(app.slug)} (${String(app.id)}, ${on ? "enabled" : "disabled"})`);
    if (on && app.id === SWITCHYARD_APP_ID) appRuleOn = true;
  }

  if (rules.some((rule) => rule.type === "required_reviewers")) {
    result.satisfiedBy = "a required reviewer";
  }
  if (environment === PROMOTE && appRuleOn) {
    result.satisfiedBy = result.satisfiedBy
      ? `${result.satisfiedBy} and Switchyard's App rule`
      : "Switchyard's App rule";
  }
  if (result.satisfiedBy === null) {
    result.problem =
      environment === PROMOTE
        ? `'${environment}' has neither a required reviewer nor Switchyard's App rule enabled`
        : `'${environment}' has no required reviewer`;
  }
  return result;
}
