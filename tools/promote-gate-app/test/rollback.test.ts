import assert from "node:assert/strict";
import { test } from "node:test";
import { readPin, rollbackDirection } from "../src/rollback.ts";

const cases: [current: string, requested: string, allowed: boolean][] = [
  // lower major.minor
  ["1.14", "1.13", true],
  ["2.0", "1.99", true],
  ["0.10", "0.9", true],
  ["1.14", "1.13.4", true],
  ["0.39.1", "0.38", true],
  // higher major.minor
  ["1.13", "1.14", false],
  ["0.9", "0.10", false],
  ["1.99.9", "2.0.0", false],
  // same minor, both full
  ["0.20.1", "0.20.0", true],
  ["0.20.10", "0.20.9", true],
  ["0.20.1", "0.20.1", false],
  ["0.20.1", "0.20.2", false],
  // a float pinned to an exact patch
  ["1.14", "1.14.2", true],
  // same minor, not naming an older version
  ["1.14.2", "1.14", false],
  ["1.14", "1.14", false],
  // signet's leading v
  ["v1.12.0", "v1.11.4", true],
  ["v1.12.0", "1.11.4", true],
  ["v1.12.0", "v1.12.1", false],
  // not a version on either side
  ["sha-280d8d7", "1.13", false],
  ["latest", "1.13", false],
  ["1.14", "sha-280d8d7", false],
  ["1.14", "1.13-rc1", false],
  ["1.14", "", false],
];
for (const [current, requested, allowed] of cases) {
  test(`${current} -> ${requested || "(empty)"}: ${allowed ? "allow" : "refuse"}`, () => {
    assert.equal(rollbackDirection(current, requested).allowed, allowed);
  });
}

test("a pin that cannot be read as a version names the way out", () => {
  assert.match(rollbackDirection("latest", "1.13").reason, /kind=promote/);
});

test("a pin is read by its exact key, once", () => {
  const file = "# A_TAG=9\nMY_A_TAG=1.0\nA_TAG=1.2\nEMPTY=\nTWICE=1\nTWICE=2\n";
  assert.equal(readPin(file, "A_TAG"), "1.2");
  assert.throws(() => readPin(file, "B_TAG"), /no pin/);
  assert.throws(() => readPin(file, "EMPTY"), /no pin/);
  assert.throws(() => readPin(file, "TWICE"), /2 times/);
});
