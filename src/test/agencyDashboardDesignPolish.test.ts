import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";

const read = (path: string) => readFileSync(resolve(process.cwd(), path), "utf8");

describe("Agency dashboard design polish", () => {
  it("keeps the Agency shell on the branded navy navigation surface", () => {
    const source = read("src/features/agency/components/AgencyLayout.tsx");
    expect(source).toContain('sidebarVariant="navy"');
    expect(source).toContain("sidebarSupport=");
    expect(source).toContain("onSignOut={() => void signOut()}");
  });

  it("provides in-page workspace shortcuts without inventing routes", () => {
    const source = read("src/features/agency/pages/AgencyDashboard.tsx");
    for (const section of ["kpi", "performance", "properties", "attention", "clients", "activity"]) {
      expect(source).toContain(`#agency-dashboard-${section}`);
      expect(source).toContain(`id="agency-dashboard-${section}"`);
    }
    expect(source).toContain('aria-label="Agency dashboard workspaces"');
    expect(source).toContain("onClick={() => void refetch()}");
  });

  it("preserves shared browser history and safe mobile drawer dismissal", () => {
    const source = read("src/shared/components/layout/PortalDeskShell.tsx");
    expect(source).toContain('aria-label="Go back"');
    expect(source).toContain('aria-label="Go forward"');
    expect(source).toContain('event.key === "Escape"');
    expect(source).toContain("navigate(-1)");
    expect(source).toContain("navigate(1)");
  });
});
