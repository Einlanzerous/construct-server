// Fixtures shared by the tests: a stub delivery-reportable.sh that records every call, and a
// sandbox to run the program or a workflow step's `run:` block in. Nothing here talks to the
// ledger, compose or the network.
import { spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync, existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
export const TOOL = resolve(HERE, "..");
export const ROOT = resolve(HERE, "../../..");
export const FAILED_TS = join(TOOL, "src/failed.ts");

// Stands in for delivery-reportable.sh. Every call appends its arguments as one line to
// $STUB_DIR/calls (an empty line is an UNFILTERED call, the behaviour SERV-567 removes).
//   --since FILE      prints $STUB_DIR/moved, what the run "recreated"
//   names             prints name=version for each from $STUB_DIR/known; a name not in it
//                     exits 3 with nothing on stdout, as compose does for an unknown name
//   no arguments      prints everything in $STUB_DIR/known
const STUB = `#!/usr/bin/env bash
printf '%s\\n' "$*" >> "$STUB_DIR/calls"
printf 'strip=%s\\n' "\${LEDGER_NAME_STRIP_SUFFIX:-}" >> "$STUB_DIR/env"
if [ "\${1:-}" = "--since" ]; then
  [ -f "$2" ] || exit 0
  cat "$STUB_DIR/moved" 2>/dev/null
  exit 0
fi
if [ "$#" -eq 0 ]; then cat "$STUB_DIR/known"; exit 0; fi
out=""
for n in "$@"; do
  line="$(grep -x -- "$n=.*" "$STUB_DIR/known" || true)"
  [ -n "$line" ] || { echo "ERROR: could not enumerate containers" >&2; exit 3; }
  out="$out$line"$'\\n'
done
printf '%s' "$out"
`;

export interface Sandbox {
  dir: string;
  reportable: string;
  out: string;
  verdict: string;
  baseline: string;
  githubOutput: string;
  calls(): string[];
  env(base?: Record<string, string>): Record<string, string>;
  known(...lines: string[]): void;
  moved(...lines: string[]): void;
  verdictFile(...names: string[]): void;
  baselineFile(): void;
  clean(): void;
}

export function sandbox(): Sandbox {
  const dir = mkdtempSync(join(tmpdir(), "delivery-report-"));
  const stubDir = join(dir, "stub");
  mkdirSync(stubDir);
  writeFileSync(join(stubDir, "calls"), "");
  writeFileSync(join(stubDir, "known"), "");
  writeFileSync(join(stubDir, "moved"), "");
  // Laid out like the checkout the workflow runs in, so a run block's relative paths resolve.
  mkdirSync(join(dir, "scripts"));
  mkdirSync(join(dir, "tools/delivery-report"), { recursive: true });
  symlinkSync(join(TOOL, "src"), join(dir, "tools/delivery-report/src"));
  const reportable = join(dir, "scripts/delivery-reportable.sh");
  writeFileSync(reportable, STUB);
  chmodSync(reportable, 0o755);
  const s: Sandbox = {
    dir,
    reportable,
    out: join(dir, "out.txt"),
    verdict: join(dir, "unhealthy.txt"),
    baseline: join(dir, "baseline.txt"),
    githubOutput: join(dir, "github-output.txt"),
    calls: () => readFileSync(join(stubDir, "calls"), "utf8").split("\n").slice(0, -1),
    env: (base = {}) => ({
      PATH: process.env.PATH ?? "",
      STUB_DIR: stubDir,
      RF_REPORTABLE: reportable,
      RF_OUT: s.out,
      RF_VERDICT_FILE: s.verdict,
      RF_BASELINE: s.baseline,
      GITHUB_OUTPUT: s.githubOutput,
      SWITCHYARD_URL: "http://127.0.0.1:9",
      SWITCHYARD_TOKEN: "test-token-not-real",
      ...base,
    }),
    known: (...lines) => writeFileSync(join(stubDir, "known"), lines.map((l) => `${l}\n`).join("")),
    moved: (...lines) => writeFileSync(join(stubDir, "moved"), lines.map((l) => `${l}\n`).join("")),
    verdictFile: (...names) => writeFileSync(s.verdict, names.map((n) => `${n}\n`).join("")),
    baselineFile: () => writeFileSync(s.baseline, ""),
    clean: () => rmSync(dir, { recursive: true, force: true }),
  };
  writeFileSync(s.githubOutput, "");
  return s;
}

export function readOut(s: Sandbox): string[] {
  return existsSync(s.out) ? readFileSync(s.out, "utf8").split("\n").filter((l) => l !== "") : [];
}

// Runs the program with ONLY the given variables (plus PATH), the way a step's env would.
export function runProgram(s: Sandbox, vars: Record<string, string>) {
  const r = spawnSync(process.execPath, [FAILED_TS], { cwd: s.dir, encoding: "utf8", env: s.env(vars) });
  return { code: r.status, stdout: r.stdout, stderr: r.stderr, lines: readOut(s) };
}
