import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const read = (path: string) => readFileSync(path, "utf8");
const shell = read("src/shared/components/layout/PortalDeskShell.tsx");

const portalLayouts = [
  ["manager", "src/features/manager/components/ManagerLayout.tsx", 'homeHref="/"'],
  ["agency", "src/features/agency/components/AgencyLayout.tsx", "homeHref={AGENCY_ROUTES.dashboard}"],
  ["landlord", "src/features/landlord/components/LandlordLayout.tsx", "homeHref={LANDLORD_ROUTES.dashboard}"],
  ["tenant", "src/features/tenant-portal/components/TenantLayout.tsx", "homeHref={TENANT_ROUTES.dashboard}"],
  ["webhost", "src/features/webhost/components/WebhostLayout.tsx", "homeHref={WEBHOST_ROUTES.dashboard}"],
] as const;

describe("global portal navigation and sign-out", () => {
  it("exposes sign-out in the persistent header as well as the navigation drawer", () => {
    expect(shell).toContain("aria-label={`Sign out of ${portalLabel}`}");
    expect(shell).toContain("onClick={onSignOut}");
    expect(shell).toContain("Sign out");
    expect(shell).toContain("aria-label={`${navLabel} navigation`}");
  });

  it("provides accessible Back and Forward controls with real SPA history tracking", () => {
    expect(shell).toContain('aria-label="Go back"');
    expect(shell).toContain('aria-label="Go forward"');
    expect(shell).toContain("useNavigationType");
    expect(shell).toContain('navigationType === "PUSH"');
    // Furthest-reached history index is React state (not a ref read during render).
    expect(shell).toContain("setFurthestHistoryIdx");
    expect(shell).not.toContain("furthestHistoryIdx.current");
    expect(shell).toContain("navigate(-1)");
    expect(shell).toContain("navigate(1)");
  });

  it("falls back to the correct portal dashboard when a page has no in-app back entry", () => {
    expect(shell).toContain("location.pathname !== homeHref");
    expect(shell).toContain("navigate(homeHref)");
    for (const [role, path, homeHref] of portalLayouts) {
      const layout = read(path);
      expect(layout, `${role} layout must use the shared shell`).toContain("PortalDeskShell");
      expect(layout, `${role} layout must wire sign out`).toContain("onSignOut=");
      expect(layout, `${role} layout must provide its own dashboard fallback`).toContain(homeHref);
    }
  });
});
