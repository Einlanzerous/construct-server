// The files the checks read, and the one parse of the reusable workflow.
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { parse } from "yaml";

const repoFile = (path: string): string =>
  fileURLToPath(new URL(`../../../.github/${path}`, import.meta.url));

export const WORKFLOW_PATH = repoFile("workflows/pr-review-reusable.yml");
export const PROMPT_PATH = repoFile("review-prompt.md");

export interface Step {
  id?: string;
  run?: string;
  env?: Record<string, unknown>;
}

export interface Workflow {
  jobs: Record<string, { env?: Record<string, unknown>; steps?: Step[] }>;
}

export const parseWorkflow = (source: string): Workflow => parse(source) as Workflow;

export const read = (path: string): string => readFileSync(path, "utf8");
