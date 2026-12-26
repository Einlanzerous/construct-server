// When each pin in `versions.env` last changed, from the checkout's history
// (SERV-495). This is what dates a service page in pages.json.

import { execFileSync } from "node:child_process";
import { dirname } from "node:path";

export interface PinDates {
  /** Variable name to commit date (ISO 8601, UTC). Absent means "not known". */
  dates: Map<string, string>;
  /** Why there are no dates at all, when the history could not be read. */
  unavailable: string | null;
}

/**
 * The commit date of the last change to each variable's line. A date is read from
 * history or not given: never the file's mtime, and never the build time.
 */
export function loadPinDates(versionsPath: string, variables: string[]): PinDates {
  const git = (...args: string[]): string =>
    execFileSync("git", args, {
      cwd: dirname(versionsPath),
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    }).trim();
  const dates = new Map<string, string>();

  try {
    // A shallow clone is not an error to git: its oldest commit appears to have
    // ADDED every line, so each pin would get a plausible and wrong date.
    if (git("rev-parse", "--is-shallow-repository") === "true") {
      return { dates, unavailable: "shallow checkout (wiki.yml needs fetch-depth: 0)" };
    }
    for (const variable of variables) {
      // -G selects commits whose diff adds or removes a matching line, so an edit
      // to a neighbouring pin or to the comments around it does not count.
      const seconds = git("log", "-1", "--format=%ct", `-G^${variable}=`, "--", versionsPath);
      if (seconds) dates.set(variable, new Date(Number(seconds) * 1000).toISOString());
    }
  } catch (error) {
    dates.clear();
    const message = error instanceof Error ? error.message.split("\n")[0] : String(error);
    return { dates, unavailable: `git history not readable: ${message}` };
  }

  return { dates, unavailable: null };
}
