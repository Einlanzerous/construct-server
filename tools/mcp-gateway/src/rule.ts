// The rule (PRINCIPLES.md §2, SERV-539): an MCP has no hostname of its own. It listens on the
// internal network and heitan, the one gateway, reaches it there.
import type { Compose, Router } from "./config.ts";

export const GATEWAY = { service: "heitan", host: "heitan.zerogravity.industries" } as const;

export interface Exception {
  host: string;
  service: string;
  // The open ticket that removes the entry. An entry no router uses fails the check.
  ticket: string;
}

export const EXCEPTIONS: readonly Exception[] = [
  { host: "mcp.zerogravity.industries", service: "switchyard-mcp", ticket: "SERV-414" },
];

export interface Violation {
  router: Router;
  reasons: string[];
}

export interface Verdict {
  violations: Violation[];
  excepted: { router: Router; ticket: string }[];
  staleExceptions: Exception[];
}

const BACKEND_VAR = /^HEITAN_BACKEND_[A-Z0-9_]+_URL$/;
const PORT_VAR = /(^|_)MCP(_HTTP)?_PORT$/;
const namesMcp = (s: string) => /(^|[^a-z0-9])mcp([^a-z0-9]|$)/i.test(s);

// Where the compose files say an MCP listens: "container:port" (or "container:*" when the
// whole container is one), with the evidence.
export function mcpListeners(compose: Compose): Map<string, string> {
  const found = new Map<string, string>();
  const add = (key: string, why: string) => {
    if (!found.has(key)) found.set(key, why);
  };
  for (const s of compose.services) {
    for (const name of s.names) {
      if (namesMcp(name) || namesMcp(s.image)) add(`${name}:*`, `compose service ${name} is named as an MCP`);
      for (const [key, value] of Object.entries(s.env)) {
        // A port this cannot read could be any of the container's.
        if (PORT_VAR.test(key)) add(`${name}:${/^\d+$/.test(value) ? value : "*"}`, `${key} on ${name}`);
      }
    }
    if (!s.names.includes(GATEWAY.service)) continue;
    for (const [key, value] of Object.entries(s.env)) {
      if (!BACKEND_VAR.test(key) || value === "") continue;
      const url = new URL(value);
      add(`${url.hostname}:${effectivePort(url)}`, `heitan reaches this MCP there (${key})`);
    }
  }
  return found;
}

export function effectivePort(url: URL): string {
  return url.port || (url.protocol === "https:" ? "443" : "80");
}

function reasonsFor(router: Router, listeners: Map<string, string>): string[] {
  const reasons: string[] = [];
  for (const target of router.targets) {
    const why = listeners.get(`${target.hostname}:${effectivePort(target)}`) ?? listeners.get(`${target.hostname}:*`);
    if (why !== undefined) reasons.push(`routes to ${target.host}: ${why}`);
    else if (namesMcp(target.hostname)) reasons.push(`routes to ${target.host}, named as an MCP`);
    if (target.hostname === GATEWAY.service) reasons.push(`routes to heitan at a second hostname`);
  }
  if (namesMcp(router.name)) reasons.push(`router ${router.name} is named as an MCP`);
  if (router.hosts.some(namesMcp)) reasons.push("the hostname is named as an MCP");
  if (router.paths.some(namesMcp)) reasons.push("the rule matches an MCP path");
  return [...new Set(reasons)];
}

export function judge(routers: Router[], compose: Compose, exceptions = EXCEPTIONS): Verdict {
  const listeners = mcpListeners(compose);
  const verdict: Verdict = { violations: [], excepted: [], staleExceptions: [] };
  const used = new Set<Exception>();
  for (const router of routers) {
    const toOnly = (service: string) =>
      router.targets.length > 0 && router.targets.every((t) => t.hostname === service);
    const atOnly = (host: string) => router.hosts.length > 0 && router.hosts.every((h) => h === host);
    if (atOnly(GATEWAY.host) && toOnly(GATEWAY.service)) continue;

    const reasons = reasonsFor(router, listeners);
    if (reasons.length === 0) continue;
    const exception = exceptions.find((e) => atOnly(e.host) && toOnly(e.service));
    if (exception === undefined) {
      verdict.violations.push({ router, reasons });
    } else {
      used.add(exception);
      verdict.excepted.push({ router, ticket: exception.ticket });
    }
  }
  verdict.staleExceptions = exceptions.filter((e) => !used.has(e));
  return verdict;
}
