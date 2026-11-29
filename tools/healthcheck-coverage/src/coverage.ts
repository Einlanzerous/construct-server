// The rule: a container is covered by a Docker health state or by a stated reason for
// having none. Anything else, including a value this file does not recognise, is uncovered.
import { type Container, type Docker, DockerError } from "./docker.ts";

export const PROJECTS = ["construct-server", "construct-server-dev", "argosy-acquisition"] as const;

export const UNPROBED_LABEL = "construct.unprobed";

// Docker also has "none", which means no healthcheck. `unhealthy` counts: coverage asks
// whether a failure can be seen, and scripts/assert-healthy.sh asks whether there is one.
const HEALTH_STATES = new Set(["starting", "healthy", "unhealthy"]);

export type Verdict = "health" | "unprobed" | "uncovered";

export function judge(c: Container): Verdict {
  if (c.health !== undefined && HEALTH_STATES.has(c.health)) return "health";
  if (c.labels[UNPROBED_LABEL]?.trim()) return "unprobed";
  return "uncovered";
}

export interface Survey {
  containers: Container[];
  // Why the list above may be incomplete. Non-empty means no verdict on the whole scope.
  failures: string[];
}

export function survey(docker: Docker): Survey {
  const result: Survey = { containers: [], failures: [] };
  for (const project of PROJECTS) {
    let ids: string[];
    try {
      ids = docker.containerIds(project);
    } catch (e) {
      if (!(e instanceof DockerError)) throw e;
      result.failures.push(`cannot read Docker: ${e.message}`);
      return result;
    }
    if (ids.length === 0) {
      result.failures.push(`project ${project} has no containers`);
    }
    for (const id of ids) {
      try {
        result.containers.push(docker.inspect(id, project));
      } catch (e) {
        if (!(e instanceof DockerError)) throw e;
        result.failures.push(`cannot inspect container ${id.slice(0, 12)} of ${project}: ${e.message}`);
      }
    }
  }
  return result;
}

export const EXIT_COVERED = 0;
export const EXIT_UNCOVERED = 1;
export const EXIT_UNREADABLE = 2;

export interface Report {
  code: number;
  out: string;
  err: string;
}

export function report({ containers, failures }: Survey): Report {
  const sorted = [...containers].sort(
    (a, b) => a.project.localeCompare(b.project) || a.name.localeCompare(b.name),
  );
  const withVerdict = (v: Verdict) => sorted.filter((c) => judge(c) === v);
  const unprobed = withVerdict("unprobed");
  const uncovered = withVerdict("uncovered");

  const out = [
    `containers read: ${sorted.length}   health state: ${withVerdict("health").length}   ` +
      `unprobed: ${unprobed.length}   uncovered: ${uncovered.length}`,
  ];
  if (unprobed.length > 0) {
    out.push("", `Unprobed, with the ${UNPROBED_LABEL} reason:`);
    for (const c of unprobed) {
      out.push(`  - ${c.name} (${c.project}, ${c.state}): ${c.labels[UNPROBED_LABEL]?.trim()}`);
    }
  }
  if (uncovered.length > 0) {
    out.push("", `UNCOVERED, no health state and no ${UNPROBED_LABEL} reason:`);
    for (const c of uncovered) {
      const blank = c.labels[UNPROBED_LABEL] === undefined ? "" : `, ${UNPROBED_LABEL} is blank`;
      out.push(`  - ${c.name} (${c.project}, ${c.state}${blank})`);
    }
  }

  const err: string[] = [];
  let code = uncovered.length > 0 ? EXIT_UNCOVERED : EXIT_COVERED;
  if (failures.length > 0) {
    code = EXIT_UNREADABLE;
    err.push(...failures.map((f) => `ERROR: ${f}`));
    err.push("Coverage is unknown: the counts above hold only what could be read.");
  } else if (code === EXIT_COVERED) {
    out.push("", "Every container in scope has a health state or a stated reason for having none.");
  }
  const text = (lines: string[]) => lines.map((l) => `${l}\n`).join("");
  return { code, out: text(out), err: text(err) };
}
