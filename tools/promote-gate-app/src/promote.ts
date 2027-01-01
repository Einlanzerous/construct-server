// What promote.yml runs (SERV-197). Inputs come from the environment, never from arguments.
//
//   node src/promote.ts route      KIND SERVICE VERSION      -> `environment=` in $GITHUB_OUTPUT; fails for a non-release VERSION
//   node src/promote.ts gate       KIND SERVICE ENVIRONMENT  -> fails unless the gate is real
//   node src/promote.ts direction  PIN_FILE PIN_KEY VERSION  -> fails unless it goes backwards
//
// Every path that is not a clear pass exits non-zero.
import { appendFileSync, readFileSync } from "node:fs";
import { checkGate, environmentFor, PROMOTE, requireEnvironment, type Read } from "./gate.ts";
import { requireRelease } from "./release.ts";
import { readPin, rollbackDirection } from "./rollback.ts";

function env(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`${name} is not set`);
  return value;
}

async function read(path: string): Promise<Read> {
  const api = process.env.GITHUB_API_URL || "https://api.github.com";
  try {
    const response = await fetch(`${api}/repos/${env("GITHUB_REPOSITORY")}${path}`, {
      headers: {
        Accept: "application/vnd.github+json",
        Authorization: `Bearer ${env("GH_TOKEN")}`,
        "X-GitHub-Api-Version": "2022-11-28",
      },
      signal: AbortSignal.timeout(20_000),
    });
    if (!response.ok) return { ok: false, reason: `HTTP ${response.status}` };
    return { ok: true, body: await response.json() };
  } catch (error) {
    return { ok: false, reason: error instanceof Error ? error.message : String(error) };
  }
}

function route(): void {
  // Before the run waits for an approval: nobody is asked to approve a version that cannot be pinned.
  // VERSION is read raw: env() would call an empty one "not set", which is also a refusal, but say why.
  requireRelease(env("SERVICE"), process.env.VERSION ?? "");
  const environment = environmentFor(env("KIND"), env("SERVICE"));
  appendFileSync(env("GITHUB_OUTPUT"), `environment=${environment}\n`);
  console.log(`${env("KIND")} of ${env("SERVICE")} waits on '${environment}'`);
}

async function gate(): Promise<void> {
  const name = process.env.ENVIRONMENT ?? "";
  const environment = requireEnvironment(name, env("KIND"), env("SERVICE"));
  const result = checkGate(
    environment,
    await read(`/environments/${environment}`),
    await read(`/environments/${environment}/deployment_protection_rules`),
  );
  console.log(`Environment: ${environment}`);
  console.log(`Rules found: ${result.seen.join(", ") || "none"}`);
  if (result.customRulesUnread) {
    console.log(`Custom rules could not be read: ${result.customRulesUnread}`);
  }
  if (result.problem) {
    const also = environment === PROMOTE ? ", or enable Switchyard's App rule" : "";
    throw new Error(
      `${result.problem}.\n` +
        "This run cannot be shown to have been gated, so it stops here.\n" +
        `If the rule is missing: under Settings > Environments > ${environment}, add a required reviewer${also}.`,
    );
  }
  console.log(`Gate present: ${result.satisfiedBy}.`);
}

function direction(): void {
  const current = readPin(readFileSync(env("PIN_FILE"), "utf8"), env("PIN_KEY"));
  const { allowed, reason } = rollbackDirection(current, env("VERSION"));
  if (!allowed) throw new Error(`rollback refused: ${reason}.`);
  console.log(`Rollback allowed: ${reason}.`);
}

const commands: Record<string, () => void | Promise<void>> = { route, gate, direction };

async function main(): Promise<void> {
  const command = commands[process.argv[2] ?? ""];
  if (!command) throw new Error("usage: promote.ts route|gate|direction");
  await command();
}

main().catch((error: unknown) => {
  console.error(`Error: ${error instanceof Error ? error.message : String(error)}`);
  console.error("Nothing was committed.");
  process.exitCode = 1;
});
