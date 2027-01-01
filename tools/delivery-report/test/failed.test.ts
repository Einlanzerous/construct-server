import assert from "node:assert/strict";
import { test } from "node:test";
import { readFileSync, writeFileSync } from "node:fs";
import { runProgram, sandbox } from "./helpers.ts";

const KNOWN = ["chronicle=1.11", "postgres=16", "switchyard=5.2", "lyceum=2.0"];

function withSandbox(fn: (s: ReturnType<typeof sandbox>) => void) {
  const s = sandbox();
  try {
    s.known(...KNOWN);
    fn(s);
  } finally {
    s.clean();
  }
}

test("dies before the deploy step (deploy skipped): no report call at all", () => {
  withSandbox((s) => {
    s.baselineFile();
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "skipped", RF_SCOPE: "FULL", RF_JOB_STATUS: "failure" });
    assert.equal(r.code, 0);
    assert.deepEqual(s.calls(), []);
    assert.deepEqual(r.lines, []);
  });
});

test("a pull error inside Deploy Stack: exactly one --since call, finds nothing, reports nothing", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved(); // nothing recreated
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "failure", RF_SCOPE: "FULL" });
    assert.deepEqual(s.calls(), [`--since ${s.baseline}`]);
    assert.deepEqual(r.lines, []);
  });
});

test("moved: --since is ONE call with no service arguments, and reports what moved", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard=5.2", "postgres=16");
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "failure", RF_SCOPE: "FULL" });
    assert.deepEqual(s.calls(), [`--since ${s.baseline}`]);
    assert.deepEqual(r.lines, ["switchyard=5.2", "postgres=16"]);
  });
});

test("moved: a missing baseline reports nothing and makes no call", () => {
  withSandbox((s) => {
    s.moved("switchyard=5.2");
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "failure", RF_SCOPE: "FULL" });
    assert.deepEqual(s.calls(), []);
    assert.deepEqual(r.lines, []);
    assert.match(r.stdout, /no baseline/);
  });
});

test("a verdict naming one service reports exactly it; a recreated healthy one is not (SERV-102)", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("postgres=16", "switchyard=5.2");
    s.verdictFile("switchyard");
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "success", RF_HEALTHY_OUTCOME: "failure", RF_SCOPE: "FULL" });
    assert.deepEqual(s.calls(), ["switchyard"]);
    assert.deepEqual(r.lines, ["switchyard=5.2"]);
  });
});

test("an EMPTY verdict file is all clear: nothing from the health branch, and moved does not run", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("postgres=16");
    s.verdictFile();
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "failure", RF_SCOPE: "FULL" });
    assert.deepEqual(s.calls(), []);
    assert.deepEqual(r.lines, []);
  });
});

test("the moved branch never runs when a verdict file exists, even on a failed deploy", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("postgres=16");
    s.verdictFile("lyceum");
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "failure", RF_SCOPE: "FULL" });
    assert.deepEqual(s.calls(), ["lyceum"]);
    assert.deepEqual(r.lines, ["lyceum=2.0"]);
  });
});

test("a scoped promote that failed reports its targets only and skips moved", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("postgres=16");
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "failure", RF_SCOPE: "SCOPED", RF_SERVICES: "lyceum switchyard " });
    assert.deepEqual(s.calls(), ["lyceum switchyard"]);
    assert.deepEqual(r.lines, ["lyceum=2.0", "switchyard=5.2"]);
  });
});

test("an empty or unset DEPLOY_SERVICES never calls the script with no names", () => {
  for (const services of [undefined, "", "   "]) {
    withSandbox((s) => {
      s.baselineFile();
      const vars: Record<string, string> = { RF_DEPLOY_OUTCOME: "failure", RF_SCOPE: "SCOPED" };
      if (services !== undefined) vars.RF_SERVICES = services;
      const r = runProgram(s, vars);
      assert.deepEqual(s.calls(), [], `services=${JSON.stringify(services)}`);
      assert.deepEqual(r.lines, []);
    });
  }
});

test("FULL and NONE scope never take the scoped branch, whatever RF_SERVICES holds", () => {
  for (const scope of ["FULL", "NONE", ""]) {
    withSandbox((s) => {
      const r = runProgram(s, { RF_DEPLOY_OUTCOME: "failure", RF_SCOPE: scope, RF_SERVICES: "lyceum" });
      assert.deepEqual(s.calls(), [], `scope=${scope}`);
      assert.deepEqual(r.lines, []);
    });
  }
});

test("only an outcome of exactly `failure` counts as a failed deploy", () => {
  for (const outcome of ["skipped", "cancelled", "success", ""]) {
    withSandbox((s) => {
      s.baselineFile();
      const r = runProgram(s, { RF_DEPLOY_OUTCOME: outcome, RF_SCOPE: "SCOPED", RF_SERVICES: "lyceum" });
      assert.deepEqual(s.calls(), [], `outcome=${outcome}`);
      assert.deepEqual(r.lines, []);
    });
  }
});

test("dev: either dev-pull or dev-up failing is a deploy failure", () => {
  for (const vars of [{ RF_PULL_OUTCOME: "failure", RF_UP_OUTCOME: "skipped" }, { RF_PULL_OUTCOME: "success", RF_UP_OUTCOME: "failure" }]) {
    withSandbox((s) => {
      s.baselineFile();
      s.moved("switchyard=5.2");
      const r = runProgram(s, { ...vars, LEDGER_NAME_STRIP_SUFFIX: "-dev" });
      assert.deepEqual(s.calls(), [`--since ${s.baseline}`]);
      assert.deepEqual(r.lines, ["switchyard=5.2"]);
      assert.equal(readFileSync(`${s.dir}/stub/env`, "utf8").trim(), "strip=-dev");
    });
  }
  withSandbox((s) => {
    s.baselineFile();
    runProgram(s, { RF_PULL_OUTCOME: "success", RF_UP_OUTCOME: "success" });
    assert.deepEqual(s.calls(), []);
  });
});

test("tier1-audit failed reports chronicle; edge-auth or isolation alone reports nothing", () => {
  withSandbox((s) => {
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "success", RF_TIER1_OUTCOME: "failure" });
    assert.deepEqual(s.calls(), ["chronicle"]);
    assert.deepEqual(r.lines, ["chronicle=1.11"]);
  });
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard=5.2");
    s.verdictFile();
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "success", RF_TIER1_OUTCOME: "success", RF_EDGE_AUTH_OUTCOME: "failure", RF_ISOLATION_OUTCOME: "failure" });
    assert.deepEqual(s.calls(), []);
    assert.deepEqual(r.lines, []);
  });
});

test("a cancelled run reports nothing on every branch", () => {
  withSandbox((s) => {
    s.baselineFile();
    s.moved("switchyard=5.2");
    s.verdictFile("switchyard");
    const r = runProgram(s, {
      RF_JOB_STATUS: "cancelled", RF_DEPLOY_OUTCOME: "failure", RF_TIER1_OUTCOME: "failure",
      RF_SCOPE: "SCOPED", RF_SERVICES: "lyceum",
    });
    assert.deepEqual(s.calls(), []);
    assert.deepEqual(r.lines, []);
  });
});

test("an unknown name (exit 3) is retried name by name; the known one is kept, the other branches still run", () => {
  withSandbox((s) => {
    s.verdictFile("ghost", "switchyard");
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "success", RF_TIER1_OUTCOME: "failure" });
    assert.deepEqual(s.calls(), ["ghost switchyard", "ghost", "switchyard", "chronicle"]);
    assert.deepEqual(r.lines, ["switchyard=5.2", "chronicle=1.11"]);
    assert.match(r.stdout, /\[broken\] input=ghost,switchyard exit=3/);
    assert.match(r.stdout, /\[broken\] retry input=ghost exit=3/);
  });
  withSandbox((s) => {
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "failure", RF_SCOPE: "SCOPED", RF_SERVICES: "ghost lyceum" });
    assert.deepEqual(r.lines, ["lyceum=2.0"]);
  });
});

test("output is deduplicated by name across branches", () => {
  withSandbox((s) => {
    s.verdictFile("chronicle");
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "success", RF_TIER1_OUTCOME: "failure" });
    assert.deepEqual(r.lines, ["chronicle=1.11"]);
  });
});

test("dev: a service the dev prober does not watch is dropped", () => {
  withSandbox((s) => {
    s.verdictFile("lyceum", "switchyard");
    const r = runProgram(s, { RF_PULL_OUTCOME: "success", UNPROBED_IN_DEV: "lyceum" });
    assert.deepEqual(r.lines, ["switchyard=5.2"]);
  });
});

test("the program truncates RF_OUT first, so stale lines never survive", () => {
  withSandbox((s) => {
    writeFileSync(s.out, "stale=1.0\n");
    const r = runProgram(s, { RF_DEPLOY_OUTCOME: "skipped" });
    assert.deepEqual(r.lines, []);
  });
  withSandbox((s) => {
    writeFileSync(s.out, "stale=1.0\n");
    const r = runProgram(s, { RF_JOB_STATUS: "cancelled" });
    assert.deepEqual(r.lines, []);
  });
});
