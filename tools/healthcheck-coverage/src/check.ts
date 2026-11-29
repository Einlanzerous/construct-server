#!/usr/bin/env node
// check.ts — which containers have neither a Docker health state nor a
// `construct.unprobed: "<reason>"` label (SATL-130). Reads Docker, changes nothing. It
// sees containers, not compose files: a service whose container was removed is not listed.
//
// Exit codes: 0 every container in scope is covered; 1 at least one is not; 2 it could not
// tell (Docker unreadable, an inspect failed, a scoped project has no containers, usage).
import { EXIT_UNREADABLE, report, survey } from "./coverage.ts";
import { Docker } from "./docker.ts";

function main(argv: string[]): number {
  if (argv.length > 0) {
    process.stderr.write(`ERROR: check.ts takes no arguments, got: ${argv.join(" ")}\n`);
    return EXIT_UNREADABLE;
  }
  const result = report(survey(new Docker()));
  process.stdout.write(result.out);
  process.stderr.write(result.err);
  return result.code;
}

// exitCode rather than exit(), which can drop output still queued on a pipe. A crash must
// not leave with Node's default 1, which here means "found an uncovered container".
try {
  process.exitCode = main(process.argv.slice(2));
} catch (e) {
  process.stderr.write(`ERROR: ${e instanceof Error ? e.stack : String(e)}\n`);
  process.exitCode = EXIT_UNREADABLE;
}
