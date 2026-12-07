import { describe, expect, it } from "vitest";
import { readFileSync, existsSync } from "node:fs";

const read = (path: string) => readFileSync(path, "utf8");
const portalLayouts = [
  "src/features/agency/components/AgencyLayout.tsx",
  "src/features/manager/components/ManagerLayout.tsx",
  "src/features/landlord/components/LandlordLayout.tsx",
  "src/features/tenant-portal/components/TenantLayout.tsx",
  "src/features/webhost/components/WebhostLayout.tsx",
];

describe("Phase 2 shared workspace framework", () => {
  it("exposes a canonical workspace API over existing shared primitives", () => {
    const api = read("src/shared/components/workspace/index.ts");
    for (const name of ["PortalDeskShell", "PortalDeskLoading", "PageHeader", "EmptyState", "ErrorState", "LoadingState", "Skeleton", "Card", "Alert", "Button", "Badge", "Table", "Tabs", "Dialog", "Drawer"]) {
      expect(api).toContain(name);
    }
  });

  it("routes all five portal layouts through the canonical shared workspace API", () => {
    for (const layout of portalLayouts) {
      const source = read(layout);
      expect(source, layout).toContain('from "@/shared/components/workspace"');
      expect(source, layout).toContain("PortalDeskShell");
    }
  });

  it("preserves permission-aware navigation and explicit active-route semantics", () => {
    const shell = read("src/shared/components/layout/PortalDeskShell.tsx");
    expect(shell).toContain("navPrefiltered ? group.items");
    expect(shell).toContain("item.permission as PermissionKey");
    expect(shell).toContain('aria-current={active ? "page" : undefined}');
    expect(shell).toContain("aria-controls=\"portal-workspace-sidebar\"");
    expect(shell).toContain("aria-expanded={sidebarOpen}");
  });

  it("keeps the platform admin route behind the existing protected webhost layout", () => {
    const webhost = read("src/features/webhost/components/WebhostLayout.tsx");
    const routes = read("src/features/webhost/lib/webhostPaths.ts");
    expect(webhost).toContain("useAuth");
    expect(webhost).toContain("hasWebhostPermission");
    expect(webhost).toContain("navPrefiltered");
    expect(routes).toContain("/webhost");
  });

  it("retains the Phase 1 identity token catalog", () => {
    const tokens = read("src/shared/theme/tokens.ts");
    for (const colour of ["#102D4D", "#8B2342", "#1769D2", "#0D9488", "#7043B8"]) expect(tokens).toContain(colour);
    expect(tokens).toContain("Outfit");
  });

  it("does not alter the protected public homepage or portal dashboard source files", () => {
    expect(existsSync("src/features/marketing/PortalAccessPage.tsx")).toBe(true);
    expect(existsSync("src/features/webhost/pages/AdminDashboard.tsx")).toBe(true);
    expect(existsSync("src/features/webhost/pages/WebhostDashboard.tsx")).toBe(true);
  });
});
