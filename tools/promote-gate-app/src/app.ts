// Pure rules for the promote gate App: key handling, the App JWT, what the App
// must look like on GitHub, and the signet commands that store it.
import { createPrivateKey, createSign, type KeyObject } from "node:crypto";

export const PROJECT = "construct-server";
export const GH_SECRET = "PROD_ENV_FILE";
export const OWNER = "Einlanzerous";

/** The PEM on one line with literal `\n`, the form Switchyard's normalizePem reads. */
export function flattenPem(pem: string): string {
  return pem.replace(/\r/g, "").trim().split("\n").join("\\n");
}

export function parseKey(pem: string): KeyObject {
  const key = createPrivateKey({ key: pem, format: "pem" });
  if (key.asymmetricKeyType !== "rsa") throw new Error("the private key is not an RSA key");
  return key;
}

export function appJwt(appId: string, key: KeyObject, nowSeconds: number): string {
  const part = (value: object) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const body = `${part({ alg: "RS256", typ: "JWT" })}.${part({
    iat: nowSeconds - 60,
    exp: nowSeconds + 9 * 60,
    iss: appId,
  })}`;
  return `${body}.${createSign("RSA-SHA256").update(body).sign(key).toString("base64url")}`;
}

export type App = { slug: string; permissions: Record<string, string>; events: string[] };
export type Installation = {
  id: number;
  repository_selection: string;
  account: { login: string };
};

/** Everything wrong with the App as GitHub reports it; empty when it is usable. */
export function appProblems(app: App): string[] {
  const problems: string[] = [];
  const need: Record<string, string> = { deployments: "write", actions: "read" };
  for (const [name, level] of Object.entries(need)) {
    if (app.permissions[name] !== level) {
      problems.push(`permission ${name} is ${app.permissions[name] ?? "not granted"}, need ${level}`);
    }
  }
  for (const name of Object.keys(app.permissions)) {
    if (!(name in need) && name !== "metadata") problems.push(`permission ${name} is not needed`);
  }
  if (!app.events.includes("deployment_protection_rule")) {
    problems.push("not subscribed to the deployment_protection_rule event");
  }
  return problems;
}

export function pickInstallation(installations: Installation[], wanted?: string): Installation {
  const mine = installations.filter(
    (i) => i.account.login === OWNER && (wanted === undefined || String(i.id) === wanted),
  );
  const [only, ...rest] = mine;
  if (!only || rest.length > 0) {
    throw new Error(
      `expected one installation on ${OWNER}${wanted ? ` with id ${wanted}` : ""}, found ${mine.length}`,
    );
  }
  if (only.repository_selection !== "selected") {
    throw new Error("the App is installed on all repositories; limit it to construct-server");
  }
  return only;
}

/** "selected" does not say which repositories: ask whether this one is among them. */
export function requireOnRepo(installation: Installation, onRepo: { id: number } | null): void {
  if (onRepo?.id !== installation.id) {
    throw new Error(`installation ${installation.id} does not include ${OWNER}/${PROJECT}; add it`);
  }
}

export type Step = { args: string[]; stdin?: string };

export function secretValues(appId: string, installationId: string, pem: string) {
  return [
    ["GITHUB_APP_ID", appId],
    ["GITHUB_APP_INSTALLATION_ID", installationId],
    ["GITHUB_APP_PRIVATE_KEY", flattenPem(pem)],
  ] as const;
}

/** Store all three, then attach them, then preflight. Values travel on stdin only. */
export function signetSteps(values: ReturnType<typeof secretValues>): Step[] {
  return [
    ...values.map(([name, value]) => ({
      args: ["set", "--project", PROJECT, "--name", name],
      stdin: value,
    })),
    ...values.map(([name]) => ({
      args: ["target", "add-key", "--project", PROJECT, "--gh-secret", GH_SECRET, "--name", name],
    })),
    { args: ["sync", "--secret", `${PROJECT}/GITHUB_APP_ID`, "--check"] },
  ];
}
