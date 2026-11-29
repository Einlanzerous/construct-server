// The check is driven as a child process with a mock `docker` first on PATH, so what is
// asserted is the exit code and output an operator gets.
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { PROJECTS } from "../src/coverage.ts";

const HERE = dirname(fileURLToPath(import.meta.url));
const CHECK = resolve(HERE, "../src/check.ts");

export interface FixtureContainer {
  id: string;
  project: string;
  inspect?: unknown;
  inspectError?: string;
  rawInspect?: string;
}

export interface Fixture {
  daemonError?: string;
  containers: FixtureContainer[];
}

export interface Spec {
  project?: string;
  state?: string;
  health?: string;
  labels?: Record<string, string> | null;
}

export function container(name: string, spec: Spec = {}): FixtureContainer {
  const { project = PROJECTS[0], state = "running", health, labels = {} } = spec;
  return {
    id: `id-${name}`,
    project,
    inspect: {
      Name: `/${name}`,
      State: { Status: state, ...(health === undefined ? {} : { Health: { Status: health } }) },
      Config: { Labels: labels },
    },
  };
}

// One healthy container in every scoped project, so a case fails only for what it adds.
export function estate(...extra: FixtureContainer[]): Fixture {
  return {
    containers: [...PROJECTS.map((project) => container(`ok-${project}`, { project, health: "healthy" })), ...extra],
  };
}

export interface Result {
  rc: number | null;
  out: string;
  err: string;
}

export function check(fixture: Fixture, args: string[] = [], path?: string): Result {
  const dir = mkdtempSync(join(tmpdir(), "healthcheck-coverage-"));
  try {
    const file = join(dir, "fixture.json");
    writeFileSync(file, JSON.stringify(fixture));
    const run = spawnSync(process.execPath, [CHECK, ...args], {
      encoding: "utf8",
      env: {
        ...process.env,
        PATH: path ?? `${join(HERE, "mock-bin")}${delimiter}${dirname(process.execPath)}${delimiter}${process.env["PATH"]}`,
        MOCK_DOCKER_FIXTURE: file,
      },
    });
    return { rc: run.status, out: run.stdout, err: run.stderr };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}
