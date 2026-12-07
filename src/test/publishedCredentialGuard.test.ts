import { describe, expect, it } from "vitest";
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join, resolve } from "node:path";

// Credentials that were once published in this (public) repository. They must never
// reappear in source, docs or scripts. Patterns are assembled at runtime so this
// file itself does not contain them verbatim.
const FORBIDDEN = [
  ["CALQULUS RMS", "@2026!"].join(""),
  ["Demo", "@2026"].join(""),
];
const SKIP_DIRS = new Set(["node_modules", ".git", "dist", "coverage", "playwright-report", "test-results"]);
const TEXT = /\.(md|txt|ts|tsx|js|mjs|cjs|sql|json|toml|ya?ml|sh|ps1|py|html|env\.example)$/i;

function walk(dir: string, out: string[] = []): string[] {
  for (const name of readdirSync(dir)) {
    if (SKIP_DIRS.has(name)) continue;
    const path = join(dir, name);
    const stat = statSync(path);
    if (stat.isDirectory()) walk(path, out);
    else if (TEXT.test(name) && stat.size < 2_000_000) out.push(path);
  }
  return out;
}

describe("published credential guard", () => {
  it("contains no previously published passwords anywhere in the repository", () => {
    const root = resolve(process.cwd());
    const offenders = walk(root).filter((file) => {
      if (file.endsWith("publishedCredentialGuard.test.ts")) return false;
      const text = readFileSync(file, "utf8");
      return FORBIDDEN.some((secret) => text.includes(secret));
    });
    expect(offenders.map((file) => file.replace(root, ""))).toEqual([]);
  });

  it("demo seeding reads its password from a secret, not source", () => {
    const seeder = readFileSync(resolve(process.cwd(), "supabase/functions/seed-demo-data/index.ts"), "utf8");
    expect(seeder).toContain('getEnv("DEMO_SEED_PASSWORD"');
    expect(seeder).not.toMatch(/const DEMO_PASSWORD = "/);
  });
});
