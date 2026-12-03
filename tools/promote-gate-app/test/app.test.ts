import assert from "node:assert/strict";
import { createVerify, generateKeyPairSync } from "node:crypto";
import { test } from "node:test";
import {
  appJwt,
  appProblems,
  flattenPem,
  parseKey,
  pickInstallation,
  requireOnRepo,
  secretValues,
  signetSteps,
} from "../src/app.ts";

// Generated per run, so no key-shaped literal lives in the repo.
const { privateKey, publicKey } = generateKeyPairSync("rsa", {
  modulusLength: 2048,
  privateKeyEncoding: { type: "pkcs1", format: "pem" },
  publicKeyEncoding: { type: "spki", format: "pem" },
});

test("the flattened key is one line and reads back", () => {
  const flat = flattenPem(privateKey.replace(/\n/g, "\r\n"));
  assert.ok(!flat.includes("\n") && !flat.includes("\r"));
  parseKey(flat.replace(/\\n/g, "\n") + "\n");
});

test("the App JWT verifies and names the App", () => {
  const [head, claims, signature] = appJwt("42", parseKey(privateKey), 1000).split(".");
  assert.ok(
    createVerify("RSA-SHA256")
      .update(`${head}.${claims}`)
      .verify(publicKey, Buffer.from(signature!, "base64url")),
  );
  assert.deepEqual(JSON.parse(Buffer.from(claims!, "base64url").toString()), {
    iat: 940,
    exp: 1540,
    iss: "42",
  });
});

test("missing, extra and unsubscribed settings are each reported", () => {
  const good = {
    slug: "gate",
    permissions: { deployments: "write", actions: "read", metadata: "read" },
    events: ["deployment_protection_rule"],
  };
  assert.deepEqual(appProblems(good), []);
  const bad = appProblems({ slug: "gate", permissions: { contents: "write" }, events: [] });
  assert.equal(bad.length, 4);
});

test("only a selected-repository installation on the owner is accepted", () => {
  const install = { id: 7, repository_selection: "selected", account: { login: "Einlanzerous" } };
  assert.equal(pickInstallation([install]).id, 7);
  assert.throws(() => pickInstallation([]));
  assert.throws(() => pickInstallation([install], "8"));
  assert.throws(() => pickInstallation([{ ...install, repository_selection: "all" }]));
});

test("no secret value appears in a command line, and nothing delivers", () => {
  const steps = signetSteps(secretValues("42", "7", privateKey));
  const argv = steps.map((s) => s.args.join(" "));
  assert.ok(!argv.join(" ").includes("PRIVATE KEY-----"));
  assert.ok(argv.filter((a) => a.startsWith("sync")).every((a) => a.endsWith("--check")));
});

test("an installation that leaves out this repository is refused", () => {
  const installation = { id: 7, account: { login: "Einlanzerous" }, repository_selection: "selected" };
  requireOnRepo(installation, { id: 7 });
  assert.throws(() => requireOnRepo(installation, null), /does not include/);
  assert.throws(() => requireOnRepo(installation, { id: 8 }), /does not include/);
});
