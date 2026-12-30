// Drives the real program over a copy of the real config files, changed one way per case.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";
import { EXCEPTIONS } from "../src/rule.ts";

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = resolve(HERE, "../../..");
const PROD = "config/traefik/dynamic/routers.yml";
const DEV = "config/traefik-dev/dynamic/routers.yml";
const COMPOSE = "docker-compose.yml";

type Edit = (root: string) => void;

function run(...edits: Edit[]) {
  const root = mkdtempSync(join(tmpdir(), "mcp-gateway-"));
  try {
    for (const path of ["config/traefik", "config/traefik-dev", COMPOSE, "docker-compose.dev.yml"]) {
      cpSync(join(REPO, path), join(root, path), { recursive: true });
    }
    for (const edit of edits) edit(root);
    const r = spawnSync(process.execPath, [resolve(HERE, "../src/check.ts"), root], { encoding: "utf8" });
    return { rc: r.status, out: r.stdout, err: r.stderr };
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

const swap = (file: string, from: string | RegExp, to: string): Edit => (root) => {
  const before = readFileSync(join(root, file), "utf8");
  const after = before.replace(from, () => to);
  assert.notEqual(after, before, `the edit to ${file} changed nothing`);
  writeFileSync(join(root, file), after);
};

function route(rule: string, url: string, name = "planted", file = PROD): Edit {
  return (root) => {
    swap(file, /^ {2}routers:\n/m, `  routers:\n    ${name}:\n      entryPoints: [internal]\n      rule: "${rule}"\n      service: ${name}\n`)(root);
    swap(file, /^ {2}services:\n/m, `  services:\n    ${name}:\n      loadBalancer:\n        servers:\n          - url: "${url}"\n`)(root);
  };
}

function fails(r: ReturnType<typeof run>, why: RegExp) {
  assert.equal(r.rc, 1, r.out + r.err);
  assert.match(r.out, /FAIL .*router planted/);
  assert.match(r.out, why);
}

test("today's config passes, and names its one exception", () => {
  const r = run();
  assert.equal(r.rc, 0, r.out + r.err);
  assert.match(r.out, /known exception: mcp\.zerogravity\.industries .* removed by SERV-414/);
});

test("the exception list holds only mcp.zerogravity.industries", () => {
  assert.deepEqual(EXCEPTIONS.map((e) => e.host), ["mcp.zerogravity.industries"]);
});

describe("an MCP with its own hostname fails", () => {
  test("a made-up MCP service", () => {
    fails(run(route("Host(`ledger-mcp.zerogravity.industries`)", "http://ledger-mcp:4099")), /named as an MCP/);
  });
  test("known only by its container name", () => {
    fails(run(route("Host(`ledger.zerogravity.industries`)", "http://ledger-mcp:4099")), /routes to ledger-mcp:4099/);
  });
  test("known only by its path", () => {
    fails(run(route("Host(`ledger.zerogravity.industries`) && PathPrefix(`/mcp`)", "http://ledger:4099")), /MCP path/);
  });
  test("known only by a hostname pattern with a group in it", () => {
    fails(run(route("HostRegexp(`^(ledger|books)-mcp[.]zerogravity[.]industries$`)", "http://ledger:4099")), /hostname is named/);
  });
  test("a listener heitan already reaches", () => {
    fails(run(route("Host(`recipes.zerogravity.industries`)", "http://cook_book:4002")), /HEITAN_BACKEND_COMMONPLACE_URL/);
  });
  test("a listener named by a *_MCP_PORT variable", () => {
    fails(
      run(
        swap(COMPOSE, /^services:\n/m, "services:\n  ledger:\n    environment:\n      LEDGER_MCP_PORT: 4098\n"),
        route("Host(`ledger.zerogravity.industries`)", "http://ledger:4098"),
      ),
      /LEDGER_MCP_PORT on ledger/,
    );
  });
  test("a listener reached by its container_name", () => {
    fails(
      run(
        swap(COMPOSE, /^services:\n/m, "services:\n  ledger:\n    container_name: books\n    environment:\n      - LEDGER_MCP_PORT=4098\n"),
        route("Host(`ledger.zerogravity.industries`)", "http://books:4098"),
      ),
      /LEDGER_MCP_PORT on books/,
    );
  });
  test("an MCP port the check cannot read counts as any port", () => {
    fails(
      run(
        swap(COMPOSE, /^services:\n/m, "services:\n  ledger:\n    environment:\n      LEDGER_MCP_PORT: ${LEDGER_PORT}\n"),
        route("Host(`ledger.zerogravity.industries`)", "http://ledger:4098"),
      ),
      /LEDGER_MCP_PORT on ledger/,
    );
  });
  test("on the dev edge", () => {
    fails(run(route("Host(`ledger-mcp-dev.zerogravity.industries`)", "http://ledger:1", "planted", DEV)), /config\/traefik-dev\/dynamic/);
  });
  test("a second hostname for heitan", () => {
    fails(run(route("Host(`gateway.zerogravity.industries`)", "http://heitan:4021")), /second hostname/);
  });
  test("heitan's hostname in front of another MCP", () => {
    fails(run(route("Host(`heitan.zerogravity.industries`) && PathPrefix(`/x`)", "http://sextant:4023")), /SEXTANT/);
  });
  test("a second MCP behind the excepted hostname", () => {
    fails(run(route("Host(`mcp.zerogravity.industries`) && PathPrefix(`/b`)", "http://sextant:4023")), /SEXTANT/);
  });
  test("a second hostname for the excepted service", () => {
    fails(run(route("Host(`tools.zerogravity.industries`)", "http://switchyard-mcp:4080")), /switchyard-mcp/);
  });
});

describe("not an MCP address", () => {
  test("a service's web port, while heitan reaches its MCP port", () => {
    const r = run(route("Host(`recipes.zerogravity.industries`)", "http://cook_book:4001"));
    assert.equal(r.rc, 0, r.out + r.err);
  });
});

test("an exception with no router left fails, so SERV-414 removes it", () => {
  const r = run(
    swap(PROD, /^ {4}switchyard-mcp:\n(?: {6}.*\n|\s*\n)+?(?=^ {4}\S)/m, ""),
  );
  assert.equal(r.rc, 1, r.out + r.err);
  assert.match(r.out, /exception for mcp\.zerogravity\.industries matches no router/);
});

describe("could not tell: exit 2", () => {
  test("a config that does not parse", () => {
    const r = run((root) => writeFileSync(join(root, PROD), "http: [\n"));
    assert.equal(r.rc, 2, r.out);
    assert.match(r.err, /cannot read config\/traefik\/dynamic\/routers\.yml/);
  });
  test("an edge with no config files", () => {
    const r = run((root) => rmSync(join(root, "config/traefik"), { recursive: true }));
    assert.equal(r.rc, 2, r.out);
    assert.match(r.err, /no file matches/);
  });
  test("a router whose service is not defined", () => {
    const r = run(swap(PROD, /service: placard$/m, "service: nowhere"));
    assert.equal(r.rc, 2, r.out);
    assert.match(r.err, /service nowhere has no loadBalancer servers/);
  });
});
