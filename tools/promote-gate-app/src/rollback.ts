// A rollback must go backwards (SERV-197). Rollbacks wait on their own environment, so
// without this check `kind: rollback` would be a way to move prod forward past the promote gate.

type Version = { major: number; minor: number; patch: number | null };

function parse(text: string): Version | null {
  const match = /^v?(\d+)\.(\d+)(?:\.(\d+))?$/.exec(text);
  if (!match) return null;
  return {
    major: Number(match[1]),
    minor: Number(match[2]),
    patch: match[3] === undefined ? null : Number(match[3]),
  };
}

export type Direction = { allowed: boolean; reason: string };

/**
 * Compares the pin on main with the requested version. It reads pins, not the running image:
 * an `X.Y` pin floats, so naming an exact patch of it is allowed (that is how a bad patch is
 * undone) even though the patch could be newer than the one running.
 */
export function rollbackDirection(current: string, requested: string): Direction {
  const from = parse(current);
  const to = parse(requested);
  if (!from) {
    return {
      allowed: false,
      reason:
        `the current pin '${current}' is not X.Y or X.Y.Z, so a rollback from it cannot be ` +
        "checked. Run kind=promote naming the version you want. For lyceum and switchyard, " +
        "first give production-promote a required reviewer and disable Switchyard's App rule " +
        "(docs/delivery-pipeline.md, \"The promote gate\")",
    };
  }
  if (!to) {
    return { allowed: false, reason: `'${requested}' is not X.Y or X.Y.Z, so it cannot be checked` };
  }

  const step = `${current} -> ${requested}`;
  const minor = to.major - from.major || to.minor - from.minor;
  if (minor < 0) return { allowed: true, reason: `${step} is an older version` };
  if (minor > 0) return { allowed: false, reason: `${step} is a newer version, not a rollback` };

  if (to.patch === null) {
    return { allowed: false, reason: `${step} does not name an older version` };
  }
  if (from.patch === null) {
    return { allowed: true, reason: `${step} pins a floating version to one exact patch` };
  }
  return to.patch < from.patch
    ? { allowed: true, reason: `${step} is an older patch` }
    : { allowed: false, reason: `${step} is not an older patch` };
}

/** The value of one `KEY=value` line in a pins file; it must be there exactly once. */
export function readPin(file: string, key: string): string {
  const values = file
    .split("\n")
    .filter((line) => line.startsWith(`${key}=`))
    .map((line) => line.slice(key.length + 1).trim());
  const [only, ...rest] = values;
  if (only === undefined || only === "") throw new Error(`no pin named '${key}'`);
  if (rest.length > 0) throw new Error(`'${key}' is pinned ${values.length} times`);
  return only;
}
