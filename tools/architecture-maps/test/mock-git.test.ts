import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, rmSync, writeFileSync } from "node:fs";
import { delimiter, join } from "node:path";
import { after, describe, test } from "node:test";
import { HERE, baseEnv, tempRoot } from "./helpers.ts";

// The mock `exec`s the real git, so picking one that leads back to itself is a loop in one process
// that nothing ends: two of them outlived their test run and wrote 40 GB of SHIM_LOG (SERV-404).
// Each run here is bounded by a short timeout and logs nothing, so a regression fails the test
// without filling the disk.
const MOCK = join(HERE, "mock-bin", "git");
const root = tempRoot();
after(() => rmSync(root, { recursive: true, force: true }));

// The shape of sweep.test.ts's per-run wrapper.
const wrapper = join(root, "git");
writeFileSync(wrapper, `#!/usr/bin/env bash\nexec '${MOCK}' "$@"\n`, { mode: 0o755 });

const realGit = (process.env["PATH"] ?? "").split(delimiter).map((d) => join(d, "git")).find((p) => existsSync(p)) ?? "git";

function run(args: string[], extra: Record<string, string>) {
  const env = baseEnv(root, { PATH: `${root}:/usr/local/bin:/usr/bin:/bin`, ...extra });
  return spawnSync(wrapper, args, { env, encoding: "utf8", timeout: 5000, killSignal: "SIGKILL" });
}

describe("the mock git cannot run itself forever (SERV-404)", () => {
  test("it refuses without MOCK_GIT_REAL instead of searching PATH", () => {
    const r = run(["--version"], {});
    assert.equal(r.signal, null, "it looped until the timeout");
    assert.notEqual(r.status, 0);
    assert.match(r.stderr, /MOCK_GIT_REAL is not set/);
  });

  for (const [name, target] of [["the wrapper", wrapper], ["the mock itself", MOCK]] as const) {
    test(`it refuses when MOCK_GIT_REAL is ${name}`, () => {
      const r = run(["--version"], { MOCK_GIT_REAL: target });
      assert.equal(r.signal, null, "it looped until the timeout");
      assert.notEqual(r.status, 0);
      assert.match(r.stderr, /leads back to the mock/);
    });
  }

  // The guard is by process, so a git that a real git alias starts through PATH still works.
  test("a second git started by the real one is not taken for a loop", () => {
    const r = run(["-c", "alias.again=!git --version", "again"], { MOCK_GIT_REAL: realGit });
    assert.equal(r.status, 0, r.stderr);
    assert.match(r.stdout, /^git version /);
  });
});
