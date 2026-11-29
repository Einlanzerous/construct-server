import assert from "node:assert/strict";
import { chmodSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, join } from "node:path";
import { test } from "node:test";
import { Docker, DockerError } from "../src/docker.ts";

test("a daemon that never answers is a DockerError, not a hang", () => {
  const dir = mkdtempSync(join(tmpdir(), "healthcheck-coverage-"));
  const path = process.env["PATH"];
  try {
    writeFileSync(join(dir, "docker"), "#!/bin/sh\nexec sleep 30\n");
    chmodSync(join(dir, "docker"), 0o755);
    process.env["PATH"] = `${dir}${delimiter}${path}`;
    assert.throws(
      () => new Docker(200).containerIds("construct-server"),
      (e: unknown) => e instanceof DockerError && /no answer within 200 ms/.test(e.message),
    );
  } finally {
    process.env["PATH"] = path;
    rmSync(dir, { recursive: true, force: true });
  }
});
