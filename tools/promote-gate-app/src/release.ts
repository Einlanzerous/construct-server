// What production may be pinned to (SERV-604): a numbered release, never a branch build.
// One definition, used by promote.yml's `route` job, which runs before the approval wait.
// scripts/assert-release-pins.sh holds the matching shape for deploy.yml (a host script
// with no Node); test/release.test.ts runs both over the same values so they cannot drift.

/** No leading zeros: `1.02` is not a number anyone released. `$` without /m is end of string, so a trailing newline fails. */
const NUMBER = "(?:0|[1-9][0-9]*)";
const MAJOR_MINOR = `${NUMBER}\\.${NUMBER}`;
const FULL = `${MAJOR_MINOR}\\.${NUMBER}`;

const SHAPES = {
  // Signet's artifact is a GitHub Release asset, and release tags carry the `v`.
  signet: new RegExp(`^v${FULL}$`),
  // SATLINK_TAG is deliberately a full version (versions.env says why).
  satlink: new RegExp(`^${FULL}$`),
  other: new RegExp(`^${MAJOR_MINOR}(?:\\.${NUMBER})?$`),
};

export function isReleaseVersion(service: string, version: string): boolean {
  const shape = service === "signet" ? SHAPES.signet : service === "satlink" ? SHAPES.satlink : SHAPES.other;
  return shape.test(version);
}

const EXPECTED: Record<string, string> = {
  signet: "vMAJOR.MINOR.PATCH, e.g. v1.9.1",
  satlink: "MAJOR.MINOR.PATCH with no 'v', e.g. 0.23.0",
};

/** Throws, with a message that says production takes numbered releases only. */
export function requireRelease(service: string, version: string): void {
  if (isReleaseVersion(service, version)) return;
  const shown = JSON.stringify(version);
  throw new Error(
    `${shown} is not a numbered release, and production takes numbered releases only.\n` +
      `Expected ${EXPECTED[service] ?? "MAJOR.MINOR or MAJOR.MINOR.PATCH, e.g. 5.2 or 5.2.0"} for ${service}.\n` +
      "A branch build (dev, main), latest, a commit sha or a pre-release is refused, for a rollback too.",
  );
}
