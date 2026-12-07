import { describe, expect, it } from "vitest";
import { readFileSync, existsSync } from "node:fs";
import { resolve } from "node:path";

// Resolve from the repo root: import.meta.url is not a file: URL under the jsdom environment.
const source = (path: string) => readFileSync(resolve(process.cwd(), "src", path), "utf8");

describe("Phase 3 portal experience contract", () => {
  it("uses the active portal identity for selected dark-sidebar navigation", () => {
    const shell = source("shared/components/layout/PortalDeskShell.tsx");
    expect(shell).toContain("bg-[var(--portal-accent)]");
    expect(shell).not.toContain("from-teal-500 to-teal-600");
  });

  it.each([
    ["Agency", "features/agency/components/AgencyLayout.tsx"],
    ["Property Manager", "features/manager/components/ManagerLayout.tsx"],
    ["Landlord", "features/landlord/components/LandlordLayout.tsx"],
    ["Tenant", "features/tenant-portal/components/TenantLayout.tsx"],
    ["Platform Admin", "features/webhost/components/WebhostLayout.tsx"],
  ])("keeps %s on the canonical shared workspace", (_portal, path) => {
    expect(source(path)).toContain("PortalDeskShell");
  });

  it("retains portal-specific source boundaries", () => {
    expect(source("features/agency/lib/useAgencyPortfolio.ts")).toContain("get_agency_portfolio_snapshot");
    expect(source("features/landlord/hooks/useLandlordPortfolio.ts")).toContain('.eq("landlord_user_id", userId)');
    expect(source("features/tenant-portal/pages/TenantPortal.tsx")).toContain("userRole?.tenant_id");
    expect(source("shared/hooks/useManagerScope.ts")).toContain("assigned_property_ids");
    expect(source("features/webhost/components/WebhostLayout.tsx")).toContain("hasWebhostPermission");
  });

  it("keeps Platform Admin behind protected webhost routes", () => {
    expect(source("app/routes.ts")).toContain('path: "/webhost", element: WebhostDashboard, protected: true');
    expect(existsSync(resolve(process.cwd(), "docs/portals/PLATFORM_ADMIN_PHASE_3_AUDIT.md"))).toBe(true);
  });
});
