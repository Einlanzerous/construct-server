// Which services may a FAILED deploy run report as failed to the delivery ledger (SERV-567)?
//
// Until now a failed run dropped the movement filter and reported every tracked service, so a
// bystander that was healthy (or never touched) got a `failed` row. This reports only a service
// the run can NAME, by four branches whose results are merged by service name:
//
//   broken   the names assert-healthy wrote to RF_VERDICT_FILE (SERV-566). A file with names is
//            those services; an EMPTY file is a verdict reached with nothing broken; NO file
//            means the run could not tell.
//   scoped   a SCOPED promote whose deploy step failed: the services it was aimed at.
//   chronicle  the tier-1 audit failed: it is chronicle's grants, so chronicle.
//   moved    the deploy step failed and there is no verdict file (the health step never ran or
//            could not tell): what the run recreated, ONE call, `--since <baseline>`, no names.
//
// Anything else (edge-auth, isolation, env guard, build, a pull that fails before `up`) names no
// service and reports nothing. Each branch runs only on a non-empty input: delivery-reportable.sh
// with no names enumerates the whole stack, which is the behaviour this replaces.
//
// Inputs are environment variables, output is RF_OUT, one `name=version` per line, deduplicated
// by name. Logs go to stdout. Exit 0 always for a decision; only a crash exits non-zero, and the
// workflow then discards RF_OUT.
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";

type Env = Record<string, string | undefined>;

const env: Env = process.env;
const out = env.RF_OUT ?? "";
if (out === "") {
  console.log("RF_OUT is not set: nowhere to write, reporting nothing.");
  process.exit(0);
}
// First thing, so a crash below can never leave the previous content to be read as this run's.
writeFileSync(out, "");

const reportable = env.RF_REPORTABLE || "./scripts/delivery-reportable.sh";
const words = (s: string | undefined): string[] => (s ?? "").split(/\s+/).filter((w) => w !== "");
const uniq = (xs: string[]): string[] => [...new Set(xs)];

// Reportable's exit 3 is `compose ps` refusing a name it does not know; 2 is a hard failure
// (ledger unreachable, missing dependency). Stdout is the `name=version` lines.
interface Result {
  code: number | null;
  lines: string[];
}

function call(args: string[]): Result {
  const r = spawnSync(reportable, args, { encoding: "utf8", env: process.env as NodeJS.ProcessEnv });
  if (r.stderr) process.stdout.write(r.stderr);
  const lines = (r.stdout ?? "").split("\n").map((l) => l.trim()).filter((l) => l !== "");
  return { code: r.status, lines };
}

// A name-filtered call. One name compose does not know fails the whole call, so on exit 3 the
// names are retried one at a time and the ones that resolve are kept.
function callNames(label: string, names: string[]): string[] {
  const whole = call(names);
  console.log(`[${label}] input=${names.join(",")} exit=${whole.code} result=${whole.lines.join(",") || "-"}`);
  if (whole.code === 0) return whole.lines;
  if (whole.code !== 3 || names.length === 1) return [];
  const kept: string[] = [];
  for (const n of names) {
    const one = call([n]);
    console.log(`[${label}] retry input=${n} exit=${one.code} result=${one.lines.join(",") || "-"}`);
    if (one.code === 0) kept.push(...one.lines);
  }
  return kept;
}

function main(): string[] {
  const jobStatus = env.RF_JOB_STATUS ?? "";
  if (jobStatus === "cancelled") {
    console.log("The run was cancelled: nothing is reported.");
    return [];
  }

  // Exactly `failure`: a skipped or cancelled step is not a failed deploy. Dev has two deploy
  // steps, pull and up; prod has one.
  const deployFailed = [env.RF_DEPLOY_OUTCOME, env.RF_PULL_OUTCOME, env.RF_UP_OUTCOME].some((o) => o === "failure");
  const scope = env.RF_SCOPE || "FULL";
  const found: string[] = [];

  // broken: the verdict file.
  const verdictPath = env.RF_VERDICT_FILE ?? "";
  const hasVerdict = verdictPath !== "" && existsSync(verdictPath);
  if (hasVerdict) {
    const names = uniq(words(readFileSync(verdictPath, "utf8"))).sort();
    if (names.length > 0) found.push(...callNames("broken", names));
    else console.log("[broken] the health step reached a verdict and nothing is broken.");
  } else {
    console.log("[broken] no verdict file: the health step did not reach a verdict.");
  }

  // scoped targets.
  if (scope === "SCOPED" && deployFailed) {
    const targets = uniq(words(env.RF_SERVICES));
    if (targets.length > 0) found.push(...callNames("scoped", targets));
    else console.log("[scoped] SCOPED but no services named: nothing to report.");
  }

  // chronicle.
  if (env.RF_TIER1_OUTCOME === "failure") found.push(...callNames("chronicle", ["chronicle"]));

  // moved: only where nothing better is known. One call, no service arguments.
  if (deployFailed && !hasVerdict && scope !== "SCOPED") {
    const baseline = env.RF_BASELINE ?? "";
    if (baseline === "" || !existsSync(baseline)) {
      console.log("[moved] no baseline: what moved is unknowable, nothing is reported for it.");
    } else {
      const r = call(["--since", baseline]);
      console.log(`[moved] input=--since ${baseline} exit=${r.code} result=${r.lines.join(",") || "-"}`);
      if (r.code === 0) found.push(...r.lines);
    }
  }
  return found;
}

// Dev only: services Switchyard tracks and the dev prober does not watch.
const skip = new Set(words(env.UNPROBED_IN_DEV));
const byName = new Map<string, string>();
for (const line of main()) {
  const name = line.split("=")[0] ?? "";
  if (skip.has(name)) {
    console.log(`skip: ${name} is not probed in dev yet (UNPROBED_IN_DEV)`);
    continue;
  }
  if (!byName.has(name)) byName.set(name, line);
}
const final = [...byName.values()];
writeFileSync(out, final.length ? `${final.join("\n")}\n` : "");
console.log(`Reporting ${final.length} service(s) failed: ${final.join(",") || "-"}`);
