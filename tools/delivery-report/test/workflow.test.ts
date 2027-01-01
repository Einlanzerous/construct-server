// The two resolve steps, EXECUTED. The step's `run:` block is cut out of the workflow (so
// these tests run the text that ships, not a copy) and run under bash in a sandbox laid out
// like the checkout, with a stub delivery-reportable.sh and, where a case needs it, a stub
// `node`. Every expression the block used to read is an env var (`RF_*`), which is also what
// lets a test drive it. Structure tests cover what a run cannot: the shape of the YAML.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, readFileSync, symlinkSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { ROOT, type Sandbox, sandbox } from "./helpers.ts";

const PROD = ".github/workflows/deploy.yml";
const DEV = ".github/workflows/deploy-dev.yml";
const PROD_STEP = "Resolve what was deployed";
const DEV_STEP = "Resolve what this run actually deployed";

const raw = (f: string) => readFileSync(`${ROOT}/${f}`, "utf8");
const code = (f: string) => raw(f).split("\n").filter((l) => !/^\s*#/.test(l));

// A step's lines: from `      - name: <name>` to the next step or the next job.
function stepLines(f: string, name: string): string[] {
  const out: string[] = [];
  let inside = false;
  for (const l of raw(f).split("\n")) {
    if (l === `      - name: ${name}`) inside = true;
    else if (inside && /^      - /.test(l)) break;
    else if (inside && /^  \S/.test(l)) break;
    if (inside) out.push(l);
  }
  assert.ok(out.length > 0, `${f}: no step named ${name}`);
  return out;
}

// The `run: |` block of a step, dedented, comment lines kept (bash ignores them).
function runBlock(f: string, name: string): string {
  const lines = stepLines(f, name);
  const at = lines.findIndex((l) => l === "        run: |");
  assert.ok(at >= 0, `${f}: ${name} has no run block`);
  const body: string[] = [];
  for (const l of lines.slice(at + 1)) {
    if (l.trim() !== "" && !l.startsWith("          ")) break;
    body.push(l.slice(10));
  }
  return body.join("\n");
}

function envBlock(f: string, name: string): string {
  const lines = stepLines(f, name);
  const at = lines.findIndex((l) => l === "        env:");
  assert.ok(at >= 0, `${f}: ${name} has no env block`);
  const body: string[] = [];
  for (const l of lines.slice(at + 1)) {
    if (!l.startsWith("          ") && l.trim() !== "") break;
    if (!/^\s*#/.test(l)) body.push(l.trim());
  }
  return body.join("\n");
}

// A PATH holding only what a run block uses, so "node absent" is really absent.
function binDir(s: Sandbox, node: "none" | "real" | "v18" | "failing"): string {
  const bin = mkdtempSync(join(s.dir, "bin-")); // fresh each call: never write through an earlier symlink
  for (const c of ["bash", "env", "cat", "grep", "awk", "sed", "printf", "echo", "rm", "tr", "head"]) {
    for (const d of ["/usr/bin", "/bin"]) {
      try {
        symlinkSync(join(d, c), join(bin, c));
        break;
      } catch {
        /* next dir or not installed: printf and echo are builtins too */
      }
    }
  }
  if (node === "real") symlinkSync(process.execPath, join(bin, "node"));
  if (node === "v18") {
    writeFileSync(join(bin, "node"), '#!/usr/bin/env bash\n[ "$1" = "--version" ] && { echo v18.19.1; exit 0; }\necho "node 18 ran the program" >> "$STUB_DIR/node-ran"\n');
    chmodSync(join(bin, "node"), 0o755);
  }
  if (node === "failing") {
    // v24 by its version, but a program that leaves a stale line in RF_OUT and exits 1.
    writeFileSync(join(bin, "node"), '#!/usr/bin/env bash\n[ "$1" = "--version" ] && { echo v24.0.0; exit 0; }\necho "stale=1.0" >> "$RF_OUT"\nexit 1\n');
    chmodSync(join(bin, "node"), 0o755);
  }
  return bin;
}

interface Run {
  code: number | null;
  stdout: string;
  outputs: string;
  status: string;
  plain: string;
  calls: string[];
}

function execute(s: Sandbox, f: string, step: string, vars: Record<string, string>, node: "none" | "real" | "v18" | "failing" = "real"): Run {
  const env = s.env(vars);
  env.PATH = binDir(s, node);
  // `bash -e`: what GitHub runs a step with when it names no shell.
  const r = spawnSync(join(env.PATH, "bash"), ["-e", "-c", runBlock(f, step)], { cwd: s.dir, encoding: "utf8", env });
  const outputs = readFileSync(s.githubOutput, "utf8");
  const status = /^status=(.*)$/m.exec(outputs)?.[1] ?? "";
  const plain = /^plain<<PLAIN_EOF\n([\s\S]*?)\nPLAIN_EOF$/m.exec(outputs)?.[1] ?? "";
  return { code: r.status, stdout: `${r.stdout}${r.stderr}`, outputs, status, plain: plain.trim(), calls: s.calls() };
}

function withSandbox(fn: (s: Sandbox) => void) {
  const s = sandbox();
  try {
    s.known("chronicle=1.11", "postgres=16", "switchyard=5.2", "lyceum=2.0", "switchyard-dev=5.3");
    fn(s);
  } finally {
    s.clean();
  }
}

// All gates green, a FULL deploy.
const PROD_OK = {
  RF_DEPLOY_OUTCOME: "success", RF_HEALTHY_OUTCOME: "success", RF_EDGE_AUTH_OUTCOME: "success",
  RF_TIER1_OUTCOME: "success", RF_ISOLATION_OUTCOME: "success", RF_JOB_STATUS: "success", RF_SCOPE: "FULL",
};
const DEV_OK = {
  RF_PULL_OUTCOME: "success", RF_UP_OUTCOME: "success", RF_HEALTH_OUTCOME: "success",
  RF_ISOLATION_OUTCOME: "success", RF_EDGE_AUTH_OUTCOME: "success", RF_JOB_STATUS: "success", RF_EVENT: "push", UNPROBED_IN_DEV: "",
};

// ── prod ────────────────────────────────────────────────────────────────────────────────

test("prod success path: --since once, the moved services reported, unchanged", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard=5.2");
    const r = execute(s, PROD, PROD_STEP, PROD_OK);
    assert.equal(r.code, 0, r.stdout);
    assert.equal(r.status, "succeeded");
    assert.deepEqual(r.calls, [`--since ${s.baseline}`]);
    assert.equal(r.plain, "switchyard=5.2");
  });
});

test("prod: env guard / build failure before deploy: status failed, zero calls, nothing reported", () => {
  withSandbox((s) => {
    s.baselineFile();
    const r = execute(s, PROD, PROD_STEP, { ...PROD_OK, RF_DEPLOY_OUTCOME: "skipped", RF_HEALTHY_OUTCOME: "skipped", RF_EDGE_AUTH_OUTCOME: "skipped", RF_TIER1_OUTCOME: "skipped", RF_ISOLATION_OUTCOME: "skipped", RF_JOB_STATUS: "failure" });
    assert.equal(r.status, "failed");
    assert.deepEqual(r.calls, []);
    assert.equal(r.plain, "");
  });
});

test("prod: a verdict naming one service reports it failed, not a recreated bystander", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("postgres=16", "switchyard=5.2");
    s.verdictFile("switchyard");
    const r = execute(s, PROD, PROD_STEP, { ...PROD_OK, RF_HEALTHY_OUTCOME: "failure", RF_EDGE_AUTH_OUTCOME: "skipped", RF_TIER1_OUTCOME: "skipped", RF_ISOLATION_OUTCOME: "skipped", RF_JOB_STATUS: "failure" });
    assert.equal(r.status, "failed");
    assert.deepEqual(r.calls, ["switchyard"]);
    assert.equal(r.plain, "switchyard=5.2");
  });
});

test("prod: plimsoll-isolation red alone is status failed and reports no service (SERV-471)", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard=5.2");
    s.verdictFile();
    const r = execute(s, PROD, PROD_STEP, { ...PROD_OK, RF_ISOLATION_OUTCOME: "failure", RF_JOB_STATUS: "failure" });
    assert.equal(r.status, "failed");
    assert.deepEqual(r.calls, []);
    assert.equal(r.plain, "");
  });
});

test("prod: the Ensure-databases gap: deploy green, no verdict, nothing reported (accepted, pinned)", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard=5.2");
    const r = execute(s, PROD, PROD_STEP, { ...PROD_OK, RF_HEALTHY_OUTCOME: "skipped", RF_EDGE_AUTH_OUTCOME: "skipped", RF_TIER1_OUTCOME: "skipped", RF_ISOLATION_OUTCOME: "skipped", RF_JOB_STATUS: "failure" });
    assert.equal(r.status, "failed");
    assert.deepEqual(r.calls, []);
  });
});

test("prod: a scoped promote failing at pull reports its target only", () => {
  withSandbox((s) => {
    s.baselineFile();
    const r = execute(s, PROD, PROD_STEP, { ...PROD_OK, RF_DEPLOY_OUTCOME: "failure", RF_SCOPE: "SCOPED", RF_SERVICES: "lyceum", RF_JOB_STATUS: "failure" });
    assert.deepEqual(r.calls, ["lyceum"]);
    assert.equal(r.plain, "lyceum=2.0");
  });
});

test("prod: cancelled reports nothing on BOTH the failed and the success branch, status still written", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard=5.2");
    s.verdictFile("switchyard");
    const failed = execute(s, PROD, PROD_STEP, { ...PROD_OK, RF_HEALTHY_OUTCOME: "failure", RF_JOB_STATUS: "cancelled" });
    assert.equal(failed.status, "failed");
    assert.deepEqual(failed.calls, []);
    assert.equal(failed.plain, "");
  });
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard=5.2");
    const ok = execute(s, PROD, PROD_STEP, { ...PROD_OK, RF_JOB_STATUS: "cancelled" });
    assert.equal(ok.status, "succeeded");
    assert.deepEqual(ok.calls, []);
    assert.equal(ok.plain, "");
  });
});

test("prod: node absent is a warning; status is still written and nothing is reported", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.verdictFile("switchyard");
    const r = execute(s, PROD, PROD_STEP, { ...PROD_OK, RF_HEALTHY_OUTCOME: "failure", RF_JOB_STATUS: "failure" }, "none");
    assert.equal(r.code, 0, r.stdout);
    assert.match(r.stdout, /::warning::node 24 or later is not on PATH \(found: none\)/);
    assert.equal(r.status, "failed");
    assert.deepEqual(r.calls, []);
    assert.equal(r.plain, "");
  });
});

test("prod: node v18 on PATH is a warning and the program is never run", () => {
  withSandbox((s) => {
    s.verdictFile("switchyard");
    const r = execute(s, PROD, PROD_STEP, { ...PROD_OK, RF_HEALTHY_OUTCOME: "failure", RF_JOB_STATUS: "failure" }, "v18");
    assert.match(r.stdout, /::warning::node 24 or later is not on PATH \(found: v18\.19\.1\)/);
    assert.equal(r.status, "failed");
    assert.deepEqual(r.calls, []);
    assert.equal(r.plain, "");
  });
});

test("prod: a program that exits non-zero has RF_OUT emptied, whatever it left in it", () => {
  withSandbox((s) => {
    writeFileSync(s.out, "stale=1.0\n");
    s.verdictFile("switchyard");
    const r = execute(s, PROD, PROD_STEP, { ...PROD_OK, RF_HEALTHY_OUTCOME: "failure", RF_JOB_STATUS: "failure" }, "failing");
    assert.match(r.stdout, /::warning::tools\/delivery-report failed/);
    assert.equal(readFileSync(s.out, "utf8"), "");
    assert.equal(r.plain, "");
    assert.equal(r.status, "failed");
  });
});

test("prod: stale lines in RF_OUT never reach the output on a cancelled or a no-branch run", () => {
  for (const vars of [{ RF_JOB_STATUS: "cancelled" }, { RF_DEPLOY_OUTCOME: "skipped", RF_JOB_STATUS: "failure" }]) {
    withSandbox((s) => {
      writeFileSync(s.out, "stale=1.0\n");
      const r = execute(s, PROD, PROD_STEP, { ...PROD_OK, ...vars });
      assert.equal(r.plain, "", JSON.stringify(vars));
      assert.doesNotMatch(r.outputs, /stale/);
    });
  }
});

// ── dev ─────────────────────────────────────────────────────────────────────────────────

test("dev success path: --since once through the dev filter, unchanged", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard-dev=5.3");
    const r = execute(s, DEV, DEV_STEP, DEV_OK);
    assert.equal(r.status, "succeeded");
    assert.deepEqual(r.calls, [`--since ${s.baseline}`]);
    assert.equal(r.plain, "switchyard-dev=5.3");
  });
});

test("dev: one unhealthy service is reported, the moved bystander is not; the name is passed to the script", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("postgres=16");
    s.verdictFile("switchyard-dev");
    const r = execute(s, DEV, DEV_STEP, { ...DEV_OK, RF_HEALTH_OUTCOME: "failure", RF_EDGE_AUTH_OUTCOME: "skipped", RF_JOB_STATUS: "failure", LEDGER_NAME_STRIP_SUFFIX: "-dev" });
    assert.equal(r.status, "failed");
    assert.deepEqual(r.calls, ["switchyard-dev"]);
    assert.equal(r.plain, "switchyard-dev=5.3");
    assert.equal(readFileSync(`${s.dir}/stub/env`, "utf8").trim(), "strip=-dev");
  });
});

test("dev: a pull failing before anything was recreated: one --since call, no row", () => {
  withSandbox((s) => {
    s.baselineFile();
    const r = execute(s, DEV, DEV_STEP, { ...DEV_OK, RF_PULL_OUTCOME: "failure", RF_UP_OUTCOME: "skipped", RF_HEALTH_OUTCOME: "skipped", RF_JOB_STATUS: "failure" });
    assert.equal(r.status, "failed");
    assert.deepEqual(r.calls, [`--since ${s.baseline}`]);
    assert.equal(r.plain, "");
  });
});

test("dev: isolation red alone reports nothing", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard-dev=5.3");
    s.verdictFile();
    const r = execute(s, DEV, DEV_STEP, { ...DEV_OK, RF_ISOLATION_OUTCOME: "failure", RF_JOB_STATUS: "failure" });
    assert.equal(r.status, "failed");
    assert.deepEqual(r.calls, []);
  });
});

// Comment 4 on the plan: dev tests dev-edge-auth for `failure` only, so a run cancelled
// during or after it reads `succeeded` and took the success path. Checking job.status before
// the if/else closes it.
test("dev: cancelled during dev-edge-auth stays `succeeded` but reports nothing", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard-dev=5.3");
    const r = execute(s, DEV, DEV_STEP, { ...DEV_OK, RF_EDGE_AUTH_OUTCOME: "cancelled", RF_JOB_STATUS: "cancelled" });
    assert.equal(r.status, "succeeded");
    assert.deepEqual(r.calls, []);
    assert.equal(r.plain, "");
    const same = execute(s, DEV, DEV_STEP, { ...DEV_OK, RF_EDGE_AUTH_OUTCOME: "success" });
    assert.deepEqual(same.calls, [`--since ${s.baseline}`]);
  });
});

test("dev: the unfiltered enrichment fallback runs on a success and never on a failed run", () => {
  const dispatch = { DISPATCH_IMAGE: "lyceum", DISPATCH_VERSION: "2.0" };
  withSandbox((s) => {
    s.baselineFile();
    const ok = execute(s, DEV, DEV_STEP, { ...DEV_OK, ...dispatch });
    assert.deepEqual(ok.calls, [`--since ${s.baseline}`, ""]);
    assert.match(ok.outputs, /enriched=lyceum=2\.0/);
  });
  withSandbox((s) => {
    s.baselineFile();
    s.verdictFile("switchyard-dev");
    const bad = execute(s, DEV, DEV_STEP, { ...DEV_OK, ...dispatch, RF_HEALTH_OUTCOME: "failure", RF_JOB_STATUS: "failure" });
    assert.ok(!bad.calls.includes(""), `an unfiltered call was made: ${JSON.stringify(bad.calls)}`);
    assert.doesNotMatch(bad.outputs, /enriched=lyceum/);
  });
});

test("dev: node absent and node v18 are warnings, not failures", () => {
  for (const node of ["none", "v18"] as const) {
    withSandbox((s) => {
      s.verdictFile("switchyard-dev");
      const r = execute(s, DEV, DEV_STEP, { ...DEV_OK, RF_HEALTH_OUTCOME: "failure", RF_JOB_STATUS: "failure" }, node);
      assert.equal(r.code, 0, r.stdout);
      assert.match(r.stdout, /::warning::node 24 or later is not on PATH/);
      assert.equal(r.status, "failed");
      assert.deepEqual(r.calls, []);
    });
  }
});

test("dev: a program that exits non-zero has RF_OUT emptied", () => {
  withSandbox((s) => {
    s.verdictFile("switchyard-dev");
    const r = execute(s, DEV, DEV_STEP, { ...DEV_OK, RF_HEALTH_OUTCOME: "failure", RF_JOB_STATUS: "failure" }, "failing");
    assert.equal(readFileSync(s.out, "utf8"), "");
    assert.equal(r.plain, "");
  });
});

// ── structure ───────────────────────────────────────────────────────────────────────────

const VERDICT = /RF_VERDICT_FILE: (\$\{\{ runner\.temp \}\}\/unhealthy-\$\{\{ github\.run_id \}\}-\$\{\{ github\.run_attempt \}\}\.txt)/;

test("the path assert-healthy writes and the path the resolve step reads are the same expression", () => {
  for (const [f, healthy, resolve] of [[PROD, "Assert nothing is unhealthy", PROD_STEP], [DEV, "Assert nothing in dev is unhealthy", DEV_STEP]] as const) {
    const writer = VERDICT.exec(stepLines(f, healthy).join("\n"))?.[1];
    const reader = VERDICT.exec(envBlock(f, resolve))?.[1];
    assert.ok(writer, `${f}: the health step has no RF_VERDICT_FILE`);
    assert.equal(reader, writer, f);
  }
  assert.match(code(PROD).join("\n"), /assert-healthy\.sh --timeout 300 --failed-out "\$RF_VERDICT_FILE"/);
  assert.match(code(DEV).join("\n"), /make dev-health-check failed_out="\$RF_VERDICT_FILE"/);
});

test("no file the steps read is a fixed /tmp path except the existing baselines", () => {
  for (const f of [PROD, DEV]) {
    const text = code(f).join("\n");
    assert.doesNotMatch(text, /\/tmp\/(dev-)?reportable\.txt/, f);
    const env = envBlock(f, f === PROD ? PROD_STEP : DEV_STEP);
    assert.match(env, /RF_OUT: \$\{\{ runner\.temp \}\}\/reportable-\$\{\{ github\.run_id \}\}-\$\{\{ github\.run_attempt \}\}\.txt/);
    assert.doesNotMatch(env, /\$RUNNER_TEMP/, "GitHub does not expand $RUNNER_TEMP in env:");
  }
});

test("the run block holds no ${{ }}: every expression is an env var the tests can drive", () => {
  for (const [f, s] of [[PROD, PROD_STEP], [DEV, DEV_STEP]] as const) assert.doesNotMatch(runBlock(f, s), /\$\{\{/, f);
});

test("status-check functions appear only in `if:` expressions, never in env or run values", () => {
  for (const f of [PROD, DEV]) {
    for (const l of code(f)) {
      if (/^\s*(-\s+)?if:/.test(l)) continue;
      assert.doesNotMatch(l, /\$\{\{[^}]*\b(always|cancelled|success|failure)\(\)/, `${f}: ${l.trim()}`);
    }
    const env = envBlock(f, f === PROD ? PROD_STEP : DEV_STEP);
    assert.doesNotMatch(env, /\b(always|cancelled|success|failure)\(/);
    assert.match(env, /RF_JOB_STATUS: \$\{\{ job\.status \}\}/);
  }
});

test("prod's status condition names plimsoll-isolation", () => {
  assert.match(envBlock(PROD, PROD_STEP), /RF_ISOLATION_OUTCOME: \$\{\{ steps\.plimsoll-isolation\.outcome \}\}/);
  assert.match(runBlock(PROD, PROD_STEP), /\[ "\$RF_ISOLATION_OUTCOME" != "success" \]/);
});

test("dev: ids dev-pull and dev-up sit on make dev-pull and make dev-up, and feed the resolve step", () => {
  assert.match(stepLines(DEV, "Pull the images dev tracks").join("\n"), /id: dev-pull[\s\S]*run: make dev-pull\s*$/);
  assert.match(stepLines(DEV, "Deploy the dev stack").join("\n"), /id: dev-up[\s\S]*run: make dev-up\s*$/);
  const env = envBlock(DEV, DEV_STEP);
  assert.match(env, /RF_PULL_OUTCOME: \$\{\{ steps\.dev-pull\.outcome \}\}/);
  assert.match(env, /RF_UP_OUTCOME: \$\{\{ steps\.dev-up\.outcome \}\}/);
  assert.match(env, /LEDGER_NAME_STRIP_SUFFIX: -dev/);
});

test("make dev-health-check passes --failed-out through", () => {
  const r = spawnSync("make", ["-n", "-C", ROOT, "dev-health-check", "failed_out=/abs/v.txt"], { encoding: "utf8" });
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stdout, /assert-healthy\.sh .*--failed-out \/abs\/v\.txt/);
});

test("node is checked in the resolve steps, never in the top-of-job tools check", () => {
  for (const [f, tools] of [[PROD, "Verify required tools are on PATH"], [DEV, "Verify required tools are on PATH"]] as const) {
    const lines = raw(f).includes(`- name: ${tools}`) ? stepLines(f, tools).filter((l) => !/^\s*#/.test(l)).join("\n") : "";
    assert.doesNotMatch(lines, /\bnode\b/, f);
  }
  assert.match(runBlock(PROD, PROD_STEP), /node --version/);
  assert.match(runBlock(DEV, DEV_STEP), /node --version/);
});

test("prod has no unfiltered enrichment fallback; dev's is reachable only when status is succeeded", () => {
  const prod = runBlock(PROD, PROD_STEP).split("\n").filter((l) => !/^\s*#/.test(l)).join("\n");
  assert.doesNotMatch(prod, /delivery-reportable\.sh\s*(2>|\||\))/);
  const dev = runBlock(DEV, DEV_STEP).split("\n").filter((l) => !/^\s*#/.test(l)).join("\n");
  assert.match(dev, /if \[ -z "\$match" \] && \[ "\$status" = "succeeded" \]; then\s+match="\$\(reportable 2>\/dev\/null/);
});
