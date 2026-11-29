// Everything read from Docker, through the CLI. A read either returns what Docker said or
// throws a DockerError; nothing here answers with an empty or default value instead.
import { execFileSync } from "node:child_process";

export class DockerError extends Error {}

export interface Container {
  name: string;
  project: string;
  state: string;
  // Absent when the container has no healthcheck.
  health: string | undefined;
  labels: Record<string, string>;
}

// A wedged daemon accepts the connection and never answers.
const DEFAULT_TIMEOUT_MS = 30_000;

export class Docker {
  private readonly timeoutMs: number;
  constructor(timeoutMs: number = DEFAULT_TIMEOUT_MS) {
    this.timeoutMs = timeoutMs;
  }

  // `--all`: a service that crashed is only listed with it, and one that drops out of the
  // list would lower the uncovered count without being covered.
  containerIds(project: string): string[] {
    const out = this.run([
      "ps",
      "--all",
      "--quiet",
      "--no-trunc",
      "--filter",
      `label=com.docker.compose.project=${project}`,
    ]);
    return out.split("\n").filter((line) => line !== "");
  }

  inspect(id: string, project: string): Container {
    return parseInspect(this.run(["inspect", "--type", "container", id]), project);
  }

  private run(args: string[]): string {
    try {
      return execFileSync("docker", args, {
        encoding: "utf8",
        stdio: ["ignore", "pipe", "pipe"],
        timeout: this.timeoutMs,
        killSignal: "SIGKILL",
        maxBuffer: 16 * 1024 * 1024,
      });
    } catch (e) {
      const err = e as NodeJS.ErrnoException & { stderr?: string; status?: number | null };
      // The CLI's own message only: the error object also holds stdout, and inspect output
      // carries the container's environment.
      const why =
        err.code === "ETIMEDOUT"
          ? `no answer within ${this.timeoutMs} ms`
          : err.stderr?.trim() || (err.status != null ? `exit ${err.status}` : (err.code ?? "unknown error"));
      throw new DockerError(`docker ${args[0]} failed: ${why}`);
    }
  }
}

const isRecord = (v: unknown): v is Record<string, unknown> =>
  typeof v === "object" && v !== null && !Array.isArray(v);

export function parseInspect(text: string, project: string): Container {
  let doc: unknown;
  try {
    doc = JSON.parse(text);
  } catch {
    // Not the parser's message, which quotes the input.
    throw new DockerError("docker inspect returned output that is not JSON");
  }
  const entry: unknown = Array.isArray(doc) && doc.length === 1 ? doc[0] : undefined;
  if (
    !isRecord(entry) ||
    typeof entry["Name"] !== "string" ||
    !isRecord(entry["State"]) ||
    typeof entry["State"]["Status"] !== "string" ||
    !isRecord(entry["Config"])
  ) {
    throw new DockerError("docker inspect returned no name, state and config for one container");
  }
  const health = entry["State"]["Health"];
  const labels: Record<string, string> = {};
  const raw = entry["Config"]["Labels"];
  if (isRecord(raw)) {
    for (const [key, value] of Object.entries(raw)) {
      if (typeof value === "string") labels[key] = value;
    }
  }
  return {
    name: entry["Name"].replace(/^\//, ""),
    project,
    state: entry["State"]["Status"],
    health: isRecord(health) && typeof health["Status"] === "string" ? health["Status"] : undefined,
    labels,
  };
}
