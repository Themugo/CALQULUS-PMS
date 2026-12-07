import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const dashboard = readFileSync("src/features/webhost/pages/AdminDashboard.tsx", "utf8");
const layout = readFileSync("src/features/webhost/components/WebhostLayout.tsx", "utf8");
const shell = readFileSync("src/shared/components/layout/PortalDeskShell.tsx", "utf8");

describe("Platform Command Centre polish", () => {
  it("presents the approved command-centre workspaces without inventing routes", () => {
    for (const label of ["Platform Command Centre", "Overview", "Organizations", "Commercial", "Operations", "Security", "Platform health"]) {
      expect(dashboard).toContain(label);
    }
    expect(dashboard).toContain("WEBHOST_ROUTES.organizations");
    expect(dashboard).toContain("WEBHOST_ROUTES.subscriptions");
    expect(dashboard).toContain("WEBHOST_ROUTES.security");
  });

  it("labels invoice-derived measures according to their actual source", () => {
    expect(dashboard).toContain("Paid invoice value · this month");
    expect(dashboard).toContain("Managers with paid subscription invoices");
    expect(dashboard).toContain("Paid-to-billed ratio · all time");
    expect(dashboard).toContain("not a complete accounting ledger");
  });

  it("keeps platform role counts distinct from unique identity and organization counts", () => {
    expect(dashboard).toContain("Manager + agency role records");
    expect(dashboard).toContain("Role records are shown as an account mix");
  });

  it("does not introduce direct tenant-table queries into the command centre", () => {
    expect(dashboard).not.toMatch(/\.from\(["']tenants["']\)/);
    expect(dashboard).toContain("withoutTenantEntities");
  });

  it("retains shared browser history, closeable mobile navigation and real sign-out wiring", () => {
    expect(layout).toContain("showHistoryNav");
    expect(layout).toContain("signOut()");
    expect(layout).toContain("sidebarVariant=");
    expect(shell).toContain('aria-label="Go back"');
    expect(shell).toContain('aria-label="Go forward"');
    expect(shell).toContain('aria-label="Close menu"');
    expect(shell).toContain('event.key === "Escape"');
  });
});
