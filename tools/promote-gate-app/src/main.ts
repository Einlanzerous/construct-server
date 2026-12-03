#!/usr/bin/env node
// Verifies the App against GitHub, then (with --apply) stores its credentials in
// Signet. It never delivers: `signet sync` stays a separate, deliberate command.
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { parseArgs } from "node:util";
import {
  GH_SECRET,
  OWNER,
  PROJECT,
  appJwt,
  appProblems,
  parseKey,
  pickInstallation,
  requireOnRepo,
  secretValues,
  signetSteps,
  type App,
  type Installation,
} from "./app.ts";

const USAGE =
  "usage: node src/main.ts --app-id <id> --pem <key.pem> [--installation-id <id>] [--apply]";

async function github<T>(path: string, jwt: string): Promise<T>;
async function github<T>(path: string, jwt: string, absent: null): Promise<T | null>;
async function github<T>(path: string, jwt: string, absent?: null): Promise<T | null> {
  const res = await fetch(`https://api.github.com${path}`, {
    headers: {
      Authorization: `Bearer ${jwt}`,
      Accept: "application/vnd.github+json",
      "User-Agent": "promote-gate-app",
    },
    signal: AbortSignal.timeout(20_000),
  });
  if (res.status === 404 && absent === null) return null;
  if (!res.ok) throw new Error(`GitHub answered ${res.status} to GET ${path}`);
  return (await res.json()) as T;
}

async function main(): Promise<void> {
  const { values } = parseArgs({
    options: {
      "app-id": { type: "string" },
      "installation-id": { type: "string" },
      pem: { type: "string" },
      apply: { type: "boolean", default: false },
    },
  });
  const appId = values["app-id"];
  if (!appId || !/^\d+$/.test(appId) || !values.pem) throw new Error(USAGE);

  const pem = readFileSync(values.pem, "utf8");
  const jwt = appJwt(appId, parseKey(pem), Math.floor(Date.now() / 1000));

  const app = await github<App>("/app", jwt);
  const problems = appProblems(app);
  if (problems.length > 0) {
    throw new Error(`fix the App on GitHub first:\n  - ${problems.join("\n  - ")}`);
  }
  const installation = pickInstallation(
    await github<Installation[]>("/app/installations", jwt),
    values["installation-id"],
  );
  requireOnRepo(
    installation,
    await github<{ id: number }>(`/repos/${OWNER}/${PROJECT}/installation`, jwt, null),
  );
  console.log(`App ${app.slug} (${appId}), installation ${installation.id}: key and settings OK`);

  const steps = signetSteps(secretValues(appId, String(installation.id), pem));
  if (!values.apply) {
    console.log("\nDry run. With --apply this runs:");
    for (const step of steps) console.log(`  signet ${step.args.join(" ")}`);
    return;
  }

  for (const step of steps) {
    console.log(`\n$ signet ${step.args.join(" ")}`);
    const result = spawnSync("signet", step.args, {
      input: step.stdin ?? "",
      stdio: ["pipe", "inherit", "inherit"],
    });
    if (result.error) throw result.error;
    if (result.status !== 0) throw new Error(`signet exited ${result.status}; stopped here`);
  }
  console.log(`
Stored and attached, not yet delivered. To deliver ${GH_SECRET}:
  signet sync --secret ${PROJECT}/GITHUB_APP_ID
  ./scripts/assert-env-keys.sh --vault`);
}

main().catch((error: unknown) => {
  console.error(error instanceof Error ? error.message : String(error));
  process.exitCode = 1;
});
