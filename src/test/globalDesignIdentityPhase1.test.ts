import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { CALQULUS_COLOR, CALQULUS_PORTAL_ACCENT, CALQULUS_SEMANTIC, CALQULUS_TYPOGRAPHY, CALQULUS_BREAKPOINT } from "@/shared/theme/tokens";
import { DEFAULT_PORTAL_IDENTITIES } from "@/core/product/portalIdentity";
import { PUBLIC_PORTALS, CALQULUS_PORTALS } from "@/core/product/portals";
import { deriveBrandPalette } from "@/core/design/deriveBrandPalette";

const css = readFileSync("src/index.css", "utf8");
const publicAccess = readFileSync("src/features/marketing/PortalAccessPage.tsx", "utf8");
const portalCatalog = readFileSync("src/core/product/portals.ts", "utf8");
const provider = readFileSync("src/core/product/PortalIdentityProvider.tsx", "utf8");

describe("Phase 1 global design identity", () => {
  it("keeps the approved five portal identities canonical and distinct", () => {
    const expected = {
      agency: "#102D4D",
      manager: "#8B2342",
      landlord: "#1769D2",
      tenant: "#0D9488",
      platform_admin: "#7043B8",
    };
    for (const [portal, hex] of Object.entries(expected)) {
      expect(CALQULUS_PORTAL_ACCENT[portal as keyof typeof CALQULUS_PORTAL_ACCENT].hex).toBe(hex);
      expect(DEFAULT_PORTAL_IDENTITIES[portal as keyof typeof DEFAULT_PORTAL_IDENTITIES].primaryHex).toBe(hex);
      expect(deriveBrandPalette(hex).approved).toBe(true);
      expect(css).toContain(`--calqulus-${portal === "platform_admin" ? "platform" : portal}: ${hex};`);
    }
    expect(new Set(Object.values(expected)).size).toBe(5);
  });

  it("keeps global brand and Outfit typography tokens authoritative", () => {
    expect(CALQULUS_COLOR.primary).toBe("#0074E6");
    expect(CALQULUS_COLOR.navyPrimary).toBe("#0A2540");
    expect(CALQULUS_COLOR.accent).toBe("#06B6D4");
    expect(CALQULUS_TYPOGRAPHY.family.sans).toContain("Outfit");
    expect(CALQULUS_BREAKPOINT.md).toBe("768px");
    expect(css).toContain('--font-sans: "Outfit"');
    expect(css).toContain("/fonts/outfit-latin-400-normal.woff2");
  });

  it("keeps semantic status colours separate from portal identity", () => {
    expect(CALQULUS_SEMANTIC.success.foreground).toBe("#2F8061");
    expect(CALQULUS_SEMANTIC.warning.foreground).toBe("#A66A16");
    expect(CALQULUS_SEMANTIC.danger.foreground).toBe("#B94A48");
    expect(CALQULUS_SEMANTIC.info.foreground).toBe("#3B82F6");
  });

  it("keeps Platform Admin out of public access while retaining its restricted route", () => {
    expect(PUBLIC_PORTALS).toEqual(["agency", "manager", "landlord", "tenant"]);
    expect(publicAccess).toContain("PUBLIC_PORTALS");
    expect(publicAccess).not.toContain("PUBLIC_ROUTES.webhostLogin");
    expect(CALQULUS_PORTALS.platform_admin.login).toBe("/webhost/login");
    expect(CALQULUS_PORTALS.platform_admin.home).toBe("/webhost");
    expect(portalCatalog).toContain("PUBLIC_PORTALS");
  });

  it("applies portal identity before paint and retains safe canonical fallbacks", () => {
    expect(provider).toContain("useLayoutEffect(() => {");
    expect(provider).toContain("DEFAULT_PORTAL_IDENTITIES");
    expect(provider).toContain("portalIdentityFromRow");
  });
});
