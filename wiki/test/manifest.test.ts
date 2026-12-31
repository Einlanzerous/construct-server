// Runs the real generator over a fixture tree with its own git history (SERV-495).

import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { after, before, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

import type { Manifest } from "../generate/emit/manifest.ts";

const WIKI_DIR = resolve(dirname(fileURLToPath(import.meta.url)), "..");

const COMPOSE = `services:
  alpha:
    image: ghcr.io/einlanzerous/alpha:\${ALPHA_TAG:-latest}
  bravo:
    image: ghcr.io/einlanzerous/bravo:\${BRAVO_TAG:-latest}
  plain:
    image: nginx:1.29-alpine
  listed:
    image: nginx:1.29-alpine
    labels:
      - "construct.healthz-port=3001"
      - "construct.unprobed=no healthcheck, on purpose"
      - "example.ref=\${WIKI_TEST_LABEL}"
  mapped:
    image: nginx:1.29-alpine
    labels:
      construct.healthz-port: "3001"
      construct.unprobed: "no healthcheck, on purpose"
      example.ref: "\${WIKI_TEST_LABEL}"
  block:
    image: nginx:1.29-alpine
    labels:
      example.note: |
        first

        <b>second</b>
`;

const ALPHA_DATE = "2026-01-10T12:00:00.000Z";
const BRAVO_DATE = "2026-02-20T12:00:00.000Z";

let scratch: string;
let fixture: string;

function git(cwd: string, date: string, ...args: string[]): void {
  execFileSync("git", ["-c", "user.name=fixture", "-c", "user.email=fixture@example.invalid", ...args], {
    cwd,
    stdio: "ignore",
    env: {
      ...process.env,
      GIT_CONFIG_GLOBAL: "/dev/null",
      GIT_AUTHOR_DATE: date,
      GIT_COMMITTER_DATE: date,
    },
  });
}

function commit(date: string, versions: string): void {
  writeFileSync(join(fixture, "versions.env"), versions);
  git(fixture, date, "add", "-A");
  git(fixture, date, "commit", "-m", "pins");
}

function generate(root: string): Manifest {
  execFileSync(
    process.execPath,
    ["--import", pathToFileURL(fileURLToPath(import.meta.resolve("tsx"))).href, join(WIKI_DIR, "generate", "index.ts")],
    {
      env: { ...process.env, WIKI_REPO_ROOT: root, WIKI_REPO_DOCS: join(scratch, "repo-docs") },
      stdio: "pipe",
    },
  );
  return JSON.parse(readFileSync(join(root, "wiki", "docs", "pages.json"), "utf8")) as Manifest;
}

function dateOf(manifest: Manifest, path: string): string | null {
  const page = manifest.pages.find((p) => p.path === path);
  assert.ok(page, `no page ${path}`);
  return page.source_changed_at;
}

before(() => {
  scratch = mkdtempSync(join(tmpdir(), "wiki-manifest-"));
  fixture = join(scratch, "estate");
  mkdirSync(join(fixture, "config", "wiki"), { recursive: true });
  copyFileSync(join(WIKI_DIR, "..", "config", "wiki", "nginx.conf"), join(fixture, "config", "wiki", "nginx.conf"));
  writeFileSync(join(fixture, "docker-compose.yml"), COMPOSE);
  writeFileSync(join(fixture, ".gitignore"), "/wiki/\n");
  git(fixture, ALPHA_DATE, "init");
  commit(ALPHA_DATE, "ALPHA_TAG=1.0\nBRAVO_TAG=1.0\n");
  // Touches bravo's line and a comment next to alpha's, but not alpha's line.
  commit(BRAVO_DATE, "# a note\nALPHA_TAG=1.0\nBRAVO_TAG=1.1\n");
});

after(() => rmSync(scratch, { recursive: true, force: true }));

describe("service page labels", () => {
  const labels = (name: string): string => {
    const page = readFileSync(join(fixture, "wiki", "docs", "services", `${name}.md`), "utf8");
    return /^## Labels\n([\s\S]*?)^## /m.exec(page)?.[1]?.trim() ?? "";
  };

  before(() => {
    process.env["WIKI_TEST_LABEL"] = "resolved-value-that-must-not-appear";
    generate(fixture);
    delete process.env["WIKI_TEST_LABEL"];
  });

  it("renders a mapping-form block exactly as a list-form one, uninterpolated (SERV-390)", () => {
    assert.equal(
      labels("listed"),
      "- `construct.healthz-port=3001`\n- `construct.unprobed=no healthcheck, on purpose`\n- `example.ref=${WIKI_TEST_LABEL}`",
    );
    assert.equal(labels("mapped"), labels("listed"));
  });

  it("keeps a block value inside its code span", () => {
    assert.equal(labels("block"), "- `example.note=first <b>second</b>`");
  });
});

describe("pages.json", () => {
  it("lists the same paths on two generations of the same inputs", () => {
    const first = generate(fixture).pages.map((p) => p.path);
    const second = generate(fixture).pages.map((p) => p.path);
    assert.ok(first.includes("services/alpha"));
    assert.deepEqual(second, first);
  });

  it("lists exactly the Markdown files of the corpus, without the extension", () => {
    const paths = generate(fixture).pages.map((p) => p.path);
    const files = readdirSync(join(fixture, "wiki", "docs"), { recursive: true, encoding: "utf8" })
      .filter((f) => f.endsWith(".md"))
      .map((f) => f.slice(0, -".md".length))
      .sort();
    assert.deepEqual(paths, files);
  });

  it("dates a pinned service from the last change to its own line, and nothing else", () => {
    const manifest = generate(fixture);
    assert.equal(dateOf(manifest, "services/alpha"), ALPHA_DATE);
    assert.equal(dateOf(manifest, "services/bravo"), BRAVO_DATE);
    assert.equal(dateOf(manifest, "services/plain"), null);
    for (const page of manifest.pages) {
      if (page.path === "services/alpha" || page.path === "services/bravo") continue;
      assert.equal(page.source_changed_at, null, page.path);
    }
  });

  it("carries the page's front matter title", () => {
    const page = generate(fixture).pages.find((p) => p.path === "versions");
    assert.equal(page?.title, "Deployed versions");
  });

  it("gives no dates from a shallow clone rather than wrong ones", () => {
    const shallow = join(scratch, "shallow");
    git(scratch, BRAVO_DATE, "clone", "--depth", "1", pathToFileURL(fixture).href, shallow);
    const manifest = generate(shallow);
    assert.equal(dateOf(manifest, "services/alpha"), null);
    assert.equal(dateOf(manifest, "services/bravo"), null);
  });
});
