// Stands in for the docker CLI, answering `ps` and `inspect` from the JSON fixture named
// by MOCK_DOCKER_FIXTURE. Any other command fails, so the check cannot start mutating.
import { readFileSync } from "node:fs";
import type { Fixture } from "./helpers.ts";

const fixture = JSON.parse(readFileSync(process.env["MOCK_DOCKER_FIXTURE"] as string, "utf8")) as Fixture;
const args = process.argv.slice(2);

function fail(message: string): never {
  process.stderr.write(`${message}\n`);
  process.exit(1);
}

if (fixture.daemonError !== undefined) fail(fixture.daemonError);

if (args[0] === "ps") {
  if (!args.includes("--all")) fail("mock docker: ps without --all");
  const project = args.at(-1)?.replace("label=com.docker.compose.project=", "") ?? "";
  for (const c of fixture.containers) {
    if (c.project === project) process.stdout.write(`${c.id}\n`);
  }
} else if (args[0] === "inspect") {
  const found = fixture.containers.find((c) => c.id === args.at(-1));
  if (found === undefined || found.inspectError !== undefined) {
    fail(found?.inspectError ?? "mock docker: no such container");
  }
  process.stdout.write(found.rawInspect ?? JSON.stringify([found.inspect]));
} else {
  fail(`mock docker: unexpected command ${args.join(" ")}`);
}
