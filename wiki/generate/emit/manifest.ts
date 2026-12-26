// pages.json (SERV-495): every page of the corpus with its path, title and the date
// its subject last changed. Tier 3 names a page `wiki:<path>`.

import { pinFor, type Estate } from "../model.ts";
import { servicePath } from "./services.ts";
import type { Page } from "./page.ts";

export interface ManifestPage {
  /** Extension-less and relative to the docs root, as Chronicle's /tier1/pages serves it. */
  path: string;
  title: string;
  source_changed_at: string | null;
}

export interface Manifest {
  pages: ManifestPage[];
}

export function buildManifest(estate: Estate, pages: Page[], pinDates: Map<string, string>): Manifest {
  const changed = new Map<string, string>();
  for (const svc of estate.prod.services) {
    const pin = pinFor(estate, svc);
    const date = pin ? pinDates.get(pin.variable) : undefined;
    if (date) changed.set(servicePath(svc.name), date);
  }

  return {
    pages: pages
      .map((page) => ({
        path: page.path,
        title: titleFrom(page),
        source_changed_at: changed.get(page.path) ?? null,
      }))
      // Code-unit order, which for these ASCII paths is the order Chronicle lists in.
      .sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0)),
  };
}

/** The title as a reader of the file gets it: from the front matter `frontmatter()` wrote. */
function titleFrom(page: Page): string {
  const value = /^---\n(?:.*\n)*?title: (".*")\n/.exec(page.body)?.[1];
  if (!value) throw new Error(`page ${page.path} has no title in its front matter`);
  return JSON.parse(value) as string;
}
