import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { isReleaseVersion, requireRelease } from "../src/release.ts";

const root = new URL("../../../", import.meta.url);
const script = new URL("scripts/assert-release-pins.sh", root).pathname;
const read = (path: string) => readFileSync(new URL(path, root), "utf8");

const refused = [
  "dev", "main", "latest", "2f641bd", "sha-2f641bd",
  "2f641bd0f3c1d2a4b5e6f708192a3b4c5d6e7f80", // a full commit sha
  "1.2.3-rc.1", "1.2.3+abc", "",
  "5.2\nx", "5.2\n", "\n5.2", "5.2\n5.3", // a line break, in every position
  " 5.2", "5.2 ", "5", "5.", ".5", "5..2", "5.2.3.4", "05.2", "5.02", "v5.2", "5.2.x", "５.２",
];
const accepted = ["5.2", "5.2.0", "0.1", "0.23.0", "1.11", "10.20.30"];

for (const version of refused) {
  test(`refused: ${JSON.stringify(version)}`, () => {
    assert.equal(isReleaseVersion("switchyard", version), false);
    assert.throws(() => requireRelease("switchyard", version), /numbered releases only/);
  });
}
for (const version of accepted) {
  test(`accepted: ${version}`, () => {
    assert.equal(isReleaseVersion("switchyard", version), true);
    assert.doesNotThrow(() => requireRelease("switchyard", version));
  });
}

test("signet keeps its vX.Y.Z rule", () => {
  for (const ok of ["v1.9.1", "v0.12.0"]) assert.equal(isReleaseVersion("signet", ok), true, ok);
  for (const no of ["1.9.1", "v1.9", "1.9", "dev", "v1.9.1-rc.1", "v1.9.1\n", ""]) {
    assert.equal(isReleaseVersion("signet", no), false, JSON.stringify(no));
  }
});

test("satlink keeps its full-version rule", () => {
  for (const ok of ["0.23.0", "1.2.3"]) assert.equal(isReleaseVersion("satlink", ok), true, ok);
  for (const no of ["0.23", "v0.23.0", "dev", "0.23.0\n", ""]) {
    assert.equal(isReleaseVersion("satlink", no), false, JSON.stringify(no));
  }
});

test("the message says production takes numbered releases only", () => {
  assert.throws(() => requireRelease("lyceum", "dev"), /production takes numbered releases only/);
  assert.throws(() => requireRelease("signet", "dev"), /vMAJOR\.MINOR\.PATCH/);
});

// The shell copy used by deploy.yml must agree with this one for every service but signet and satlink.
test("scripts/assert-release-pins.sh --tag agrees with isReleaseVersion", () => {
  for (const version of [...refused, ...accepted]) {
    const run = spawnSync("bash", [script, "--tag", version]);
    assert.equal(run.status === 0, isReleaseVersion("switchyard", version), JSON.stringify(version));
  }
});

// ---- deploy.yml's check, over what compose would render ----

/** Every `image: ghcr.io/einlanzerous/...:${KEY:-latest}` in the compose file, with its pin key. */
function firstPartyImages(): { repo: string; key: string }[] {
  const found = [...read("docker-compose.yml").matchAll(/image: *(ghcr\.io\/einlanzerous\/[^ :]+):\$\{([A-Z0-9_]+):-latest\}/g)];
  return found.map((m) => ({ repo: m[1]!, key: m[2]! }));
}
function pins(file: string): Map<string, string> {
  return new Map([...file.matchAll(/^([A-Z0-9_]+_TAG)=(.*)$/gm)].map((m) => [m[1]!, m[2]!.trim()]));
}
function check(lines: string[]) {
  const run = spawnSync("bash", [script], { input: lines.join("\n") + "\n", encoding: "utf8" });
  return { status: run.status, out: run.stdout + run.stderr };
}
function rendered(overrides: Record<string, string> = {}): string[] {
  const all = pins(read("versions.env"));
  return firstPartyImages().map(({ repo, key }) => `${repo}:${overrides[key] ?? all.get(key) ?? "latest"}`);
}

test("every first-party image in compose has a pin in versions.env", () => {
  const all = pins(read("versions.env"));
  const images = firstPartyImages();
  assert.ok(images.length > 20);
  for (const { key } of images) assert.ok(all.has(key), `${key} has no pin`);
});

test("the current versions.env passes deploy.yml's check", () => {
  const { status, out } = check([...rendered(), "docker.io/amir20/dozzle:latest", "cloudflare/cloudflared:2026.1.0", "postgres:17@sha256:" + "a".repeat(64)]);
  assert.equal(status, 0, out);
});

test("an altered versions.env is refused, naming the image, and the dev tag is not the prod rule's business", () => {
  for (const bad of ["dev", "main", "latest", "sha-2f641bd", "1.2.3-rc.1", "1.2.3+abc", ""]) {
    const { status, out } = check(rendered({ SWITCHYARD_TAG: bad }));
    assert.equal(status, 1, `${JSON.stringify(bad)}: ${out}`);
    assert.match(out, /ghcr\.io\/einlanzerous\/switchyard\/backend:/);
    assert.match(out, /numbered release/);
  }
  for (const ok of ["5.2", "5.2.0"]) assert.equal(check(rendered({ SWITCHYARD_TAG: ok })).status, 0);
});

test("a first-party digest ref and an empty compose output are refused", () => {
  assert.equal(check(["ghcr.io/einlanzerous/x@sha256:" + "a".repeat(64)]).status, 1);
  assert.equal(check([]).status, 1);
});

test("dev-versions.env is outside the rule: deploy-dev.yml does not call the check", () => {
  assert.doesNotMatch(read(".github/workflows/deploy-dev.yml"), /assert-release-pins/);
  assert.match(read(".github/workflows/deploy.yml"), /assert-release-pins\.sh/);
});

// ---- promote.yml wiring ----

test("promote.yml's route job passes version through env, not inline, and calls route", () => {
  const workflow = read(".github/workflows/promote.yml");
  const route = /- name: Choose the environment[\s\S]*?promote\.ts route/.exec(workflow)?.[0];
  assert.ok(route, "route step not found");
  assert.match(route, /VERSION: \$\{\{ inputs\.version \}\}/);
  assert.doesNotMatch(route.split("run: |")[1]!, /\$\{\{/);
});

test("promote.yml's run-name is unchanged: Switchyard matches runs by it", () => {
  const line = /^run-name: .*$/m.exec(read(".github/workflows/promote.yml"))?.[0];
  assert.equal(
    line,
    "run-name: ${{ inputs.kind }} ${{ inputs.service }} → ${{ inputs.version }}${{ inputs.requested_by && format(' · {0}', inputs.requested_by) || '' }}",
  );
});
