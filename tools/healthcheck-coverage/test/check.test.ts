import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { PROJECTS } from "../src/coverage.ts";
import { check, container, estate } from "./helpers.ts";

describe("covered", () => {
  test("every container has a health state or a reason: exit 0", () => {
    const r = check(estate(container("proxy", { labels: { "construct.unprobed": "no probe in the image" } })));
    assert.equal(r.rc, 0, r.err);
    assert.match(r.out, /containers read: 4 {3}health state: 3 {3}unprobed: 1 {3}uncovered: 0/);
    assert.match(r.out, /proxy \(construct-server, running\): no probe in the image/);
    assert.equal(r.err, "");
  });

  for (const health of ["starting", "healthy", "unhealthy"]) {
    test(`health state ${health} covers`, () => {
      assert.equal(check(estate(container("svc", { health }))).rc, 0);
    });
  }

  test("a container outside the scoped projects is not read", () => {
    const r = check(estate(container("stray", { project: "construct-comfyui" })));
    assert.equal(r.rc, 0, r.out);
    assert.doesNotMatch(r.out, /stray/);
  });
});

describe("uncovered", () => {
  for (const project of PROJECTS) {
    test(`neither in ${project}: exit 1, named`, () => {
      const r = check(estate(container("bare", { project })));
      assert.equal(r.rc, 1, r.err);
      assert.match(r.out, new RegExp(`- bare \\(${project}, running\\)`));
      assert.match(r.out, /uncovered: 1$/m);
      assert.doesNotMatch(r.out, /Every container/);
    });
  }

  for (const reason of ["", " \t "]) {
    test(`a blank reason ${JSON.stringify(reason)} does not cover`, () => {
      const r = check(estate(container("blank", { labels: { "construct.unprobed": reason } })));
      assert.equal(r.rc, 1, r.err);
      assert.match(r.out, /- blank \(construct-server, running, construct\.unprobed is blank\)/);
    });
  }

  for (const health of ["none", "", "something-new"]) {
    test(`health status ${JSON.stringify(health)} is not a health state`, () => {
      const r = check(estate(container("svc", { health })));
      assert.equal(r.rc, 1, r.err);
      assert.match(r.out, /- svc /);
    });
  }

  for (const state of ["exited", "created", "restarting", "paused", "dead"]) {
    test(`containers in state ${state} are counted`, () => {
      const r = check(estate(container("down", { state })));
      assert.equal(r.rc, 1, r.err);
      assert.match(r.out, new RegExp(`- down \\(construct-server, ${state}\\)`));
    });
  }

  test("a completed one-shot still needs a reason", () => {
    const r = check(estate(container("init", { state: "exited", labels: { "construct.oneshot": "true" } })));
    assert.equal(r.rc, 1, r.err);
    assert.match(r.out, /- init /);
  });

  test("a container with no labels at all is uncovered", () => {
    assert.equal(check(estate(container("nolabels", { labels: null }))).rc, 1);
  });
});

describe("could not tell", () => {
  test("Docker unreadable: exit 2 with the reason", () => {
    const r = check({ daemonError: "Cannot connect to the Docker daemon", containers: [] });
    assert.equal(r.rc, 2, r.out);
    assert.match(r.err, /cannot read Docker: docker ps failed: Cannot connect to the Docker daemon/);
    assert.doesNotMatch(r.out, /Every container/);
  });

  test("no docker on PATH: exit 2 with the reason", () => {
    const r = check(estate(), [], "/nonexistent");
    assert.equal(r.rc, 2, r.out);
    assert.match(r.err, /cannot read Docker: docker ps failed: ENOENT/);
  });

  test("a failed inspect: exit 2, even when everything else is covered", () => {
    const broken = { ...container("gone"), inspectError: "Error: No such container: id-gone" };
    const r = check(estate(broken));
    assert.equal(r.rc, 2, r.out);
    assert.match(r.err, /cannot inspect container id-gone of construct-server: docker inspect failed: Error: No such container/);
    assert.doesNotMatch(r.out, /Every container/);
  });

  for (const [what, rawInspect] of [
    ["that is not JSON", "SECRET=hunter2 {"],
    ["that is an empty list", "[]"],
    ["without a state", JSON.stringify([{ Name: "/x", Config: { Env: ["SECRET=hunter2"] } }])],
  ] as const) {
    test(`inspect output ${what}: exit 2, output not echoed`, () => {
      const r = check(estate({ ...container("odd"), rawInspect }));
      assert.equal(r.rc, 2, r.out);
      assert.match(r.err, /cannot inspect container id-odd/);
      assert.doesNotMatch(r.out + r.err, /hunter2/);
    });
  }

  for (const empty of PROJECTS) {
    test(`project ${empty} has no containers: exit 2 with the reason`, () => {
      const fixture = estate();
      fixture.containers = fixture.containers.filter((c) => c.project !== empty);
      const r = check(fixture);
      assert.equal(r.rc, 2, r.out);
      assert.match(r.err, new RegExp(`project ${empty} has no containers`));
      assert.doesNotMatch(r.out, /Every container/);
    });
  }

  test("an unreadable scope still names what it found uncovered", () => {
    const broken = { ...container("gone"), inspectError: "boom" };
    const r = check(estate(broken, container("bare")));
    assert.equal(r.rc, 2);
    assert.match(r.out, /- bare /);
  });

  test("an argument is refused", () => {
    const r = check(estate(), ["argosy"]);
    assert.equal(r.rc, 2);
    assert.match(r.err, /takes no arguments/);
  });
});
