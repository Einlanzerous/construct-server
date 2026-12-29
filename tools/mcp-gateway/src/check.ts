#!/usr/bin/env node
// check.ts — no estate MCP has a public address of its own; heitan is the one gateway
// (PRINCIPLES.md §2, SERV-539). Reads the Traefik and compose files, nothing live.
//
// Usage: node src/check.ts [repo root]
// Exit codes: 0 the rule holds; 1 it does not; 2 it could not tell.
//
// It cannot see a hostname that exists only as a Cloudflare tunnel route pointed straight at a
// container: those live in the dashboard, and the estate's all point at Traefik.
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { ConfigError, readCompose, readRouters } from "./config.ts";
import { GATEWAY, judge } from "./rule.ts";

function main(argv: string[]): number {
  const root = resolve(argv[0] ?? resolve(dirname(fileURLToPath(import.meta.url)), "../../.."));
  const routers = readRouters(root);
  const { violations, excepted, staleExceptions } = judge(routers, readCompose(root));

  console.log(`routers read: ${routers.length}   MCP routers besides ${GATEWAY.host}: ${violations.length + excepted.length}`);
  for (const { router, ticket } of excepted) {
    console.log(`  known exception: ${router.hosts.join(", ")} (router ${router.name}), removed by ${ticket}`);
  }
  for (const { router, reasons } of violations) {
    console.log(`FAIL  ${router.hosts.join(", ") || "(any host)"} — router ${router.name} in ${router.file}`);
    for (const reason of reasons) console.log(`        ${reason}`);
  }
  if (violations.length > 0) {
    console.log(
      "\nAn MCP has no hostname of its own. Remove the router, keep the MCP on construct_net, and add it to\n" +
        "heitan as a backend (HEITAN_BACKEND_<NAME>_URL). Rule: PRINCIPLES.md §2. Runbook: docs/zerogravity-edge.md §5.",
    );
  }
  for (const e of staleExceptions) {
    console.log(`FAIL  the exception for ${e.host} matches no router: delete it from tools/mcp-gateway/src/rule.ts (${e.ticket})`);
  }
  if (violations.length + staleExceptions.length > 0) return 1;
  console.log(`ok    every other MCP is reached only through ${GATEWAY.host}`);
  return 0;
}

try {
  process.exitCode = main(process.argv.slice(2));
} catch (e) {
  // A crash must not leave with Node's default 1, which here means "the rule is broken".
  console.error(`ERROR: ${e instanceof ConfigError ? e.message : e instanceof Error ? e.stack : String(e)}`);
  process.exitCode = 2;
}
