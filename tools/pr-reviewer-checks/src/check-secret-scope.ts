// Fails when a Cloudflare Access secret of the shared reviewer is reachable from
// anywhere but the two steps that call Switchyard.
//
// The service token opens Cloudflare's edge to the whole Switchyard application,
// and the reviewer reads pull request content. At job or workflow level every
// step would hold it; in `triage` a job that needs no credential would.
//
// Usage: node src/check-secret-scope.ts [workflow.yml]
// Exit 0 clean, 1 on a finding, 2 when the file cannot be read or parsed.
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parseWorkflow, read, WORKFLOW_PATH } from "./workflow.ts";

/** Step ids in the `review` job that call Switchyard. */
export const SWITCHYARD_STEPS = ["ticket", "review"];

/** env variable to the reusable secret that fills it. */
const VARIABLES: Record<string, string> = {
  CF_ACCESS_CLIENT_ID: "cf_access_client_id",
  CF_ACCESS_CLIENT_SECRET: "cf_access_client_secret",
};

/** The only value allowed: empty on a self-hosted runner, so no header is sent. */
const gated = (secret: string): string =>
  `\${{ runner.environment == 'github-hosted' && secrets.${secret} || '' }}`;

// Secret names and contexts are case-insensitive to GitHub.
const MENTION = /cf_access_client_(id|secret)/i;
const SECRET_REFERENCE = /secrets\s*\.\s*cf_access_client_/i;
// Ways to reach a secret without naming it.
const WHOLE_CONTEXT = /tojson\s*\(\s*secrets\s*\)|\bsecrets\s*\[|\bsecrets\s*\.\s*\*/i;
const PERSISTS = /cf_access_client_.*GITHUB_(ENV|OUTPUT)/i;

export function checkSecretScope(source: string): string[] {
  const workflow = parseWorkflow(source);
  const problems: string[] = [];
  const allowedSteps = new Map<string, string>();

  for (const [index, step] of (workflow.jobs.review?.steps ?? []).entries()) {
    if (step.id && SWITCHYARD_STEPS.includes(step.id)) {
      allowedSteps.set(`jobs.review.steps.${index}`, step.id);
    }
  }
  for (const id of SWITCHYARD_STEPS) {
    const step = workflow.jobs.review?.steps?.find((s) => s.id === id);
    if (!step) {
      problems.push(`jobs.review has no step with id "${id}"`);
      continue;
    }
    for (const [variable, secret] of Object.entries(VARIABLES)) {
      if (step.env?.[variable] !== gated(secret)) {
        problems.push(`step "${id}": env.${variable} must be exactly ${gated(secret)}`);
      }
    }
  }

  const visit = (node: unknown, path: string[]): void => {
    const at = path.join(".");
    // The declarations, and prose about them.
    if (at === "on.workflow_call.secrets") return;
    if (at.startsWith("on.workflow_call.inputs.") && path.at(-1) === "description") return;

    if (typeof node === "string") {
      if (WHOLE_CONTEXT.test(node)) {
        problems.push(`${at}: reaches the secrets context as a whole or by a computed name`);
      }
      if (!MENTION.test(node)) return;
      const step = allowedSteps.get(path.slice(0, 4).join("."));
      // The env values of the two steps were compared exactly above.
      if (step && path[4] === "env" && Object.hasOwn(VARIABLES, path[5] ?? "")) return;
      // Their scripts may read the shell variable, never interpolate the secret
      // or hand it to later steps.
      if (step && path[4] === "run" && !SECRET_REFERENCE.test(node) && !PERSISTS.test(node)) return;
      problems.push(`${at}: Cloudflare Access secret outside the steps that call Switchyard`);
      return;
    }
    if (node === null || typeof node !== "object") return;
    for (const [key, value] of Object.entries(node)) {
      const child = [...path, key];
      if (MENTION.test(key)) {
        const inAllowedEnv = allowedSteps.has(path.slice(0, 4).join(".")) && path[4] === "env";
        if (!inAllowedEnv && at !== "on.workflow_call.secrets") {
          problems.push(`${child.join(".")}: Cloudflare Access secret outside the steps that call Switchyard`);
        }
      }
      visit(value, child);
    }
  };
  visit(workflow, []);

  return [...new Set(problems)];
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const path = process.argv[2] ?? WORKFLOW_PATH;
  let problems: string[];
  try {
    problems = checkSecretScope(read(path));
  } catch (error) {
    console.error(`cannot check ${path}: ${(error as Error).message}`);
    process.exit(2);
  }
  for (const problem of problems) console.error(problem);
  if (problems.length > 0) process.exit(1);
  console.log(`${path}: Cloudflare Access secrets are scoped to the Switchyard steps`);
}
