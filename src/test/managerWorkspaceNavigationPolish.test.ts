import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";

const read = (path: string) => readFileSync(path, "utf8");

describe("manager workspace navigation and visual shell", () => {
  const dashboard = read("src/features/dashboard/pages/Dashboard.tsx");
  const layout = read("src/features/manager/components/ManagerLayout.tsx");

  it("persists the selected workspace in the URL for refresh, bookmarks and history", () => {
    expect(dashboard).toContain("useSearchParams");
    expect(dashboard).toContain('searchParams.get("workspace")');
    expect(dashboard).toContain("setSearchParams(nextParams, { preventScrollReset: true })");
    expect(dashboard).toContain('nextParams.delete("workspace")');
    expect(dashboard).toContain('nextParams.set("workspace", workspace)');
  });

  it("exposes accessible tabs and a correctly labelled tab panel", () => {
    expect(dashboard).toContain('role="tablist"');
    expect(dashboard).toContain('role="tab"');
    expect(dashboard).toContain('aria-controls="manager-workspace-panel"');
    expect(dashboard).toContain('role="tabpanel"');
    expect(dashboard).toContain('aria-labelledby={`manager-workspace-tab-${activeDeskTab}`}');
    expect(dashboard).toContain('event.key === "ArrowRight"');
  });

  it("uses the manager-specific CALQULUS navy shell without changing shared portal defaults", () => {
    expect(layout).toContain('sidebarVariant="navy"');
    expect(layout).toContain('brandSubtitle="Property management"');
    expect(layout).toContain('homeHref="/"');
    expect(layout).toContain("onSignOut={() => void signOut()}");
  });
});
