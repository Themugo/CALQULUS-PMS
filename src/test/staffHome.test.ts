import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { staffHomeFor } from "@/features/dashboard/lib/staffHome";
import type { SubmanagerPermissions } from "@/features/auth/AuthContext";

const none: SubmanagerPermissions = {
  can_view_properties: false, can_view_tenants: false, can_view_leases: false, can_view_invoices: false,
  can_view_maintenance: false, can_view_contracts: false, can_view_activity_logs: false,
  restrict_to_assigned_properties: false, can_record_payments: false, can_edit_tenants: false,
  can_manage_maintenance: false, can_create_invoices: false, can_approve_moveouts: false,
  can_send_notices: false, can_upload_documents: false, assigned_property_ids: [], manager_id: null,
};
const read = (p: string) => fs.readFileSync(path.join(process.cwd(), p), "utf8");

describe("staff role homes", () => {
  it("narrow profiles land on the matching home", () => {
    expect(staffHomeFor({ ...none, can_view_invoices: true, can_record_payments: true })).toBe("accountant");
    expect(staffHomeFor({ ...none, can_view_leases: true, can_edit_tenants: true })).toBe("leasing");
    expect(staffHomeFor({ ...none, can_view_maintenance: true, can_manage_maintenance: true })).toBe("maintenance");
    expect(staffHomeFor({ ...none, can_view_tenants: true, can_send_notices: true })).toBe("support");
  });
  it("broad or missing profiles keep the full dashboard", () => {
    expect(staffHomeFor({ ...none, can_view_invoices: true, can_view_leases: true })).toBe("full");
    expect(staffHomeFor(null)).toBe("full");
    expect(staffHomeFor(none)).toBe("full");
  });
  it("role homes are routed, and governance panels are collapsed", () => {
    const r = read("src/app/routes.ts");
    expect(r).toContain('path: "/", element: SubmanagerHome');
    expect(r).toContain('path: "/dashboard/accountant", element: AccountantDashboard');
    expect(r).not.toContain('path: "/dashboard/accountant", redirect');
    const d = read("src/features/dashboard/pages/Dashboard.tsx");
    expect(d).toContain('title="Finance and governance"');
    expect(read("src/features/statements/pages/Statements.tsx")).toContain("AgencyLandlordStatementPack manager");
  });
});
