// Reads the two kinds of file the rule is decided from: Traefik's dynamic config and the
// compose files. Anything unreadable throws a ConfigError; nothing is skipped quietly.
import { globSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { parse } from "yaml";

export class ConfigError extends Error {}

export interface Router {
  file: string;
  name: string;
  rule: string;
  hosts: string[];
  paths: string[];
  targets: URL[];
}

export interface Service {
  // The compose name and, when it differs, the container_name: both resolve on the network.
  names: string[];
  image: string;
  env: Record<string, string>;
}

export interface Compose {
  services: Service[];
}

type Dict = Record<string, unknown>;
const isDict = (v: unknown): v is Dict => typeof v === "object" && v !== null && !Array.isArray(v);
const dict = (v: unknown): Dict => (isDict(v) ? v : {});

function load(root: string, file: string): Dict {
  let doc: unknown;
  try {
    doc = parse(readFileSync(join(root, file), "utf8"));
  } catch (e) {
    throw new ConfigError(`cannot read ${file}: ${e instanceof Error ? e.message.split("\n")[0] : String(e)}`);
  }
  if (!isDict(doc)) throw new ConfigError(`${file} is not a YAML mapping`);
  return doc;
}

function files(root: string, pattern: string): string[] {
  const found = globSync(pattern, { cwd: root }).sort();
  if (found.length === 0) throw new ConfigError(`no file matches ${pattern}`);
  return found;
}

// `${NAME:-default}` and `${NAME-default}` read as the default; any other variable stays as
// written, and the caller treats it as unknown.
const withDefaults = (s: string) => s.replace(/\$\{\w+:?-([^{}]*)\}/g, "$1");

// The values inside `Matcher(`a`, `b`)`, for every matcher whose name fits. Each value is read
// quote to quote, because a HostRegexp value may hold parentheses of its own.
const VALUE = /`[^`]*`|"[^"]*"|'[^']*'/;
const CALL = new RegExp(`(\\w+)\\(\\s*((?:${VALUE.source})(?:\\s*,\\s*(?:${VALUE.source}))*)\\s*\\)`, "g");

function matched(rule: string, matcher: RegExp): string[] {
  const values: string[] = [];
  for (const [, name = "", args = ""] of rule.matchAll(CALL)) {
    if (!matcher.test(name)) continue;
    for (const [value] of args.matchAll(new RegExp(VALUE, "g"))) values.push(value.slice(1, -1));
  }
  return values;
}

export function readRouters(root: string): Router[] {
  const routers: Router[] = [];
  for (const pattern of ["config/traefik/dynamic/*.{yml,yaml}", "config/traefik-dev/dynamic/*.{yml,yaml}"]) {
    // A router may name a service another file of the same edge defines.
    const docs = files(root, pattern).map((file) => ({ file, doc: load(root, file) }));
    for (const kind of ["http", "tcp"]) {
      const services = new Map<string, unknown>();
      for (const { doc } of docs) {
        for (const [name, s] of Object.entries(dict(dict(doc[kind])["services"]))) services.set(name, s);
      }
      for (const { file, doc } of docs) {
        for (const [name, raw] of Object.entries(dict(dict(doc[kind])["routers"]))) {
          const { rule, service } = dict(raw);
          if (typeof rule !== "string" || typeof service !== "string") {
            throw new ConfigError(`${file}: router ${name} has no rule or no service`);
          }
          routers.push({
            file,
            name,
            rule,
            hosts: matched(rule, /^Host(Regexp|SNI|SNIRegexp)?$/).map((h) => h.toLowerCase()),
            paths: matched(rule, /^Path(Prefix|Regexp)?$/),
            targets: targetsOf(service.replace(/@file$/, ""), services, `${file}: router ${name}`),
          });
        }
      }
    }
  }
  return routers;
}

function targetsOf(name: string, services: Map<string, unknown>, where: string): URL[] {
  const servers = dict(dict(services.get(name))["loadBalancer"])["servers"];
  if (!Array.isArray(servers) || servers.length === 0) {
    throw new ConfigError(`${where}: service ${name} has no loadBalancer servers to read`);
  }
  return servers.map((s) => {
    const { url, address } = dict(s);
    const target = typeof url === "string" ? url : typeof address === "string" ? `tcp://${address}` : "";
    if (!URL.canParse(target)) throw new ConfigError(`${where}: service ${name} has a server with no readable url`);
    return new URL(target);
  });
}

export function readCompose(root: string): Compose {
  const services: Service[] = [];
  for (const file of files(root, "docker-compose*.yml")) {
    for (const [name, raw] of Object.entries(dict(load(root, file)["services"]))) {
      const { image, environment, container_name: alias } = dict(raw);
      services.push({
        names: typeof alias === "string" && alias !== name ? [name, alias] : [name],
        image: typeof image === "string" ? image : "",
        env: readEnv(environment),
      });
    }
  }
  return { services };
}

function readEnv(raw: unknown): Record<string, string> {
  const env: Record<string, string> = {};
  if (Array.isArray(raw)) {
    for (const entry of raw) {
      const text = String(entry);
      const eq = text.indexOf("=");
      if (eq > 0) env[text.slice(0, eq)] = withDefaults(text.slice(eq + 1));
    }
  } else {
    for (const [name, value] of Object.entries(dict(raw))) env[name] = withDefaults(String(value ?? ""));
  }
  return env;
}
