import { describe, expect, it } from "vitest";
import { DEFAULT_PORTAL_IDENTITIES } from "@/core/product/portalIdentity";
import { portalLoginPath } from "@/features/auth/lib/authFlow";

describe("Platform Admin login identity and recovery routing", () => {
  it("retains the distinct premium-purple platform identity", () => {
    expect(DEFAULT_PORTAL_IDENTITIES.platform_admin.primaryHex).toBe("#7043B8");
    expect(DEFAULT_PORTAL_IDENTITIES.platform_admin.name).toBe("Platform Administration");
  });

  it("returns password recovery to the dedicated Platform Admin login route", () => {
    expect(portalLoginPath("webhost")).toBe("/webhost/login");
  });

  it("keeps the login page implementation isolated from dashboard route definitions", async () => {
    const source = await import("node:fs/promises");
    const page = await source.readFile("src/features/auth/pages/WebhostAuth.tsx", "utf8");
    expect(page).toContain("Platform Command Centre");
    expect(page).toContain("ensureSignedInRole([\"webhost\"])");
    expect(page).toContain("navigate(\"/webhost\", { replace: true })");
    expect(page).not.toContain("WebhostDashboard");
  });
});
