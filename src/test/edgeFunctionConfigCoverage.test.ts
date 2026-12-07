import { describe, expect, it } from "vitest";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { resolve } from "node:path";

const root = process.cwd();
const fnRoot = resolve(root, "supabase/functions");
const config = readFileSync(resolve(root, "supabase/config.toml"), "utf8");

const functionDirs = readdirSync(fnRoot).filter(
  (name) => !name.startsWith("_") && statSync(resolve(fnRoot, name)).isDirectory() && existsSync(resolve(fnRoot, name, "index.ts")),
);

function declaredBlock(name: string): string | null {
  const match = config.match(new RegExp(`\\[functions\\.${name.replace(/[-]/g, "\\-")}\\]\\s*\\n([^\\[]*)`));
  return match ? match[1] : null;
}

describe("Edge Function exposure is explicitly declared", () => {
  it("declares every deployable function directory in supabase/config.toml", () => {
    const undeclared = functionDirs.filter((name) => declaredBlock(name) === null);
    expect(undeclared).toEqual([]);
  });

  it("declares verify_jwt explicitly for every function", () => {
    const missing = functionDirs.filter((name) => !/verify_jwt\s*=\s*(true|false)/.test(declaredBlock(name) ?? ""));
    expect(missing).toEqual([]);
  });

  it("every verify_jwt=false function enforces an alternative control in source", () => {
    const control = /withMiddleware|rejectUnlessServiceOrCron|isServiceOrCron|identifyUserServiceOrCron|auth\.getUser|timingSafeEqual|verifyPaystackSignature|constructEvent|x-paystack-signature|stripe-signature|checkRateLimit|isAllowedCallbackIp|verifyUnsubscribeToken|verifyTwilioSignature|verifySharedSecret|SERVICE_KEY\}`/;
    const unprotected = functionDirs
      .filter((name) => /verify_jwt\s*=\s*false/.test(declaredBlock(name) ?? ""))
      .filter((name) => !control.test(readFileSync(resolve(fnRoot, name, "index.ts"), "utf8")));
    expect(unprotected).toEqual([]);
  });

  it("keeps the four previously undeclared functions on their intended exposure", () => {
    expect(declaredBlock("accept-admin-invitation")).toMatch(/verify_jwt = false/);
    for (const name of ["send-admin-invitation", "create-agency-landlord-account", "retry-notification-failure"]) {
      expect(declaredBlock(name), name).toMatch(/verify_jwt = true/);
    }
  });

  it("health-check only exposes detail and metrics to service/cron callers", () => {
    const src = readFileSync(resolve(fnRoot, "health-check/index.ts"), "utf8");
    expect(src).toContain("const privileged = isServiceOrCron(req);");
    expect(src).toMatch(/const detailed = privileged &&/);
    expect(src).toMatch(/const includeMetrics = privileged &&/);
  });
});
