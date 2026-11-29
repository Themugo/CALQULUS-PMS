import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";

const dir = path.resolve(__dirname, "../../supabase/migrations");
const read = (name: string) => fs.readFileSync(path.join(dir, name), "utf8");
const files = fs.readdirSync(dir).filter((f) => f.endsWith(".sql"));

describe("fresh-database onboarding regressions (found by replaying the full chain)", () => {
  it("manager approval trigger only references columns manager_profiles has", () => {
    const sql = read("20260811000003_auth_privileged_action_hardening.sql");
    expect(sql).not.toContain("OLD.tier_id");
    expect(sql).toContain("OLD.subscription_tier IS DISTINCT FROM NEW.subscription_tier");
  });

  it("every default manager tier has property limits, so new managers can create a property", () => {
    const sql = read("20260909000028_legacy_tier_property_limits.sql");
    for (const tier of ["starter", "growth", "professional"]) expect(sql).toContain(`('${tier}','residential'`);
  });

  it("landlord invitation acceptance conflicts on the real (property, landlord) key", () => {
    const sql = read("20260909000029_accept_landlord_invitation_coowner_key.sql");
    expect(sql).toContain("ON CONFLICT (property_id, landlord_user_id)");
    expect(sql).not.toMatch(/ON CONFLICT \(property_id\)\s/);
  });

  it("migration versions are unique and ordered", () => {
    const versions = files.map((f) => f.split("_")[0]);
    expect(new Set(versions).size).toBe(versions.length);
    expect([...files].sort()).toEqual(files.slice().sort());
  });
});

import { readFileSync as __rf } from "node:fs";
describe("money-correctness regressions", () => {
  it("apply-penalties charges one penalty per invoice, on the balance, never on penalties", () => {
    const s = __rf("supabase/functions/apply-penalties/index.ts", "utf8");
    expect(s).toContain("p_generation_key: `penalty:${invoice.id}`");
    expect(s).not.toMatch(/penalty:\$\{invoice\.id\}:\$\{today\}/);
    expect(s).toContain('.neq("invoice_type", "penalty")');
    expect(s).toContain("balance_due");
  });
  it("no function reads the non-existent payments.paid_at/method/reference columns", () => {
    for (const f of ["generate-landlord-statement", "export-excel", "reconcile"]) {
      const s = __rf(`supabase/functions/${f}/index.ts`, "utf8");
      expect(s, f).not.toMatch(/\.(gte|lte|order)\("paid_at"/);
    }
  });
  it("landlord statement never runs an unscoped payments query and applies revenue share", () => {
    const s = __rf("supabase/functions/generate-landlord-statement/index.ts", "utf8");
    expect(s).toContain("revenue_share_pct");
    expect(s).toContain("propIds.length === 0");
  });
});

describe("landlord invitation delivery", () => {
  it("both invite call sites deliver the email and do not claim success when it fails", () => {
    for (const f of ["src/features/landlord/components/LandlordLinksManager.tsx", "src/features/properties/components/PropertyLandlordTab.tsx"]) {
      const s = __rf(f, "utf8");
      expect(s, f).toContain("deliverLandlordInvitation(invitation)");
      expect(s, f).toContain("email not sent");
    }
    const fn = __rf("supabase/functions/send-landlord-invitation/index.ts", "utf8");
    expect(fn).toContain("inv.manager_id !== user.id");
    expect(fn).toContain("/landlord/invitation?token=");
    expect(__rf("supabase/config.toml", "utf8")).toContain("[functions.send-landlord-invitation]");
  });
});

describe("late penalties are configured by the business, never hardcoded", () => {
  it("apply-penalties has no built-in default penalty and resolves the owner's policy", () => {
    const f = __rf("supabase/functions/apply-penalties/index.ts", "utf8");
    expect(f).toContain("resolve_late_penalty_policy");
    expect(f).toContain("policy?.enabled === true");
    expect(f).not.toMatch(/\?\? true/);
    expect(f).not.toMatch(/\?\? 5\b/);
  });
  it("manager, agency and landlord each have a policy card; migration defaults to off", () => {
    expect(__rf("src/features/landlord/pages/LandlordSettings.tsx", "utf8")).toContain('ownerRole="landlord"');
    expect(__rf("src/features/agency/pages/AgencySettings.tsx", "utf8")).toContain('ownerRole="agency"');
    expect(__rf("src/features/settings/pages/Settings.tsx", "utf8")).toContain("LatePenaltyPolicyCard");
    const m = __rf("supabase/migrations/20260909000034_late_penalty_policies.sql", "utf8");
    expect(m).toContain("enabled boolean NOT NULL DEFAULT false");
    expect(m).toContain("NO penalty");
  });
});

describe("governed forgiveness (waive / discount / write-off)", () => {
  const m = __rf("supabase/migrations/20260909000035_invoice_adjustments_waive_discount_writeoff.sql", "utf8");
  it("is an immutable, reasoned ledger with operator and owner authority only", () => {
    expect(m).toContain("char_length(btrim(reason)) >= 5");
    expect(m).toContain("Adjustment ledger rows are immutable");
    expect(m).toContain("WHEN auth.role() = 'service_role' THEN 'service'");
    expect(m).toContain("p_invoice.manager_id = auth.uid()");
    expect(m).toContain("pl.landlord_user_id = auth.uid()");
    expect(m).not.toMatch(/GRANT (INSERT|UPDATE|DELETE)[^;]*invoice_adjustments/);
  });
  it("never touches paid_amount (forgiven money is not cash) and the UI exposes the action", () => {
    expect(m).not.toMatch(/paid_amount\s*=/);
    expect(__rf("src/features/billing/components/InvoiceTable.tsx", "utf8")).toContain("Waive / discount / write off");
    expect(__rf("src/features/properties/components/PropertyBillingTab.tsx", "utf8")).toContain("InvoiceAdjustmentDialog");
  });
  it("billing table no longer claims a reminder was sent when none was", () => {
    expect(__rf("src/features/billing/pages/Billing.tsx", "utf8")).not.toContain('title: "Reminder Sent"');
  });
});

describe("webhost control centre regressions", () => {
  it("every column AuthContext selects from admin_permissions exists in the schema", () => {
    const ctx = __rf("src/features/auth/AuthContext.tsx", "utf8");
    expect(ctx).toContain("can_manage_platform_settings");
    const mig = __rf("supabase/migrations/20260909000036_admin_permissions_platform_settings_flag.sql", "utf8");
    expect(mig).toContain("ALTER TABLE public.admin_permissions");
    expect(mig).toContain("ADD COLUMN IF NOT EXISTS can_manage_platform_settings");
  });
  it("the webhost sidebar is not re-filtered with the manager RBAC map (it hid every item)", () => {
    expect(__rf("src/features/webhost/components/WebhostLayout.tsx", "utf8")).toContain("navPrefiltered");
    expect(__rf("src/shared/components/layout/PortalDeskShell.tsx", "utf8")).toContain("navPrefiltered ? group.items");
  });
  it("webhost header has Back/Forward and sign-out survives a network failure", () => {
    const shell = __rf("src/shared/components/layout/PortalDeskShell.tsx", "utf8");
    expect(shell).toContain('aria-label="Go back"');
    expect(shell).toContain('aria-label="Go forward"');
    expect(__rf("src/features/auth/AuthContext.tsx", "utf8")).toContain("scope: 'local'");
  });
  it("platform admins are invited, never created with a password typed by another admin", () => {
    const f = __rf("src/features/webhost/components/PlatformAdminManagement.tsx", "utf8");
    expect(f).toContain("send-admin-invitation");
    expect(f).not.toContain("auth.signUp");
    expect(f).not.toContain("Initial Password");
  });
  it("RPC argument names used by the app match the database (meters, tenant payment details)", () => {
    expect(__rf("src/features/units/components/UnitUtilityMeters.tsx", "utf8")).not.toMatch(/p_meter_id: null/);
    expect(__rf("src/features/properties/components/AddTenantToPropertyDialog.tsx", "utf8")).not.toContain("p_manager_id:");
  });
});

describe("agency shell and per-property regression", () => {
  const read = (p: string) => fs.readFileSync(p, "utf8") as string;

  it("every portal shell shows Back/Forward by default", () => {
    expect(read("src/shared/components/layout/PortalDeskShell.tsx")).toMatch(/showHistoryNav = true/);
  });

  it("agency Attention tile jumps to the list on the same page, not back to the dashboard", () => {
    const src = read("src/features/agency/pages/AgencyDashboard.tsx");
    expect(src).toContain('"#agency-dashboard-attention"');
    expect(src).not.toMatch(/attentionCount \? AGENCY_ROUTES\.dashboard/);
  });

  it("property page has a Staff tab backed by property assignments", () => {
    expect(read("src/features/properties/pages/PropertyDetail.tsx")).toContain('value="staff"');
    expect(read("src/features/properties/components/PropertyStaffTab.tsx")).toContain("submanager_property_assignments");
  });
});

describe("sign-in redirects and webhost error states", () => {
  const read = (p: string) => fs.readFileSync(p, "utf8") as string;
  it("payer and agency login pages send every role to its own home", () => {
    expect(read("src/features/auth/lib/roleHome.ts")).toContain('case "payer"');
    expect(read("src/features/auth/pages/PayerPortalAuth.tsx")).toContain("roleHomePath");
    expect(read("src/features/auth/pages/AgencyAuth.tsx")).toContain("roleHomePath");
  });
  it("webhost registry pages show an error instead of silent zeros", () => {
    for (const f of ["AdminUsers", "AdminApplications", "AdminDeployments"]) {
      expect(read(`src/features/webhost/pages/${f}.tsx`)).toContain("ErrorState");
    }
    expect(read("src/features/webhost/pages/AdminUsers.tsx")).toContain("if (error) throw error");
  });
});

describe("agency money layer", () => {
  const read = (p: string) => fs.readFileSync(p, "utf8") as string;
  it("agency has payouts, approvals and ageing wired into nav, routes and dashboard", () => {
    const nav = read("src/shared/navigation/portalNavigation.ts");
    expect(nav).toContain("AGENCY_ROUTES.payouts");
    expect(nav).toContain("AGENCY_ROUTES.approvals");
    const routes = read("src/app/routes.ts");
    expect(routes).toContain('"/agency/payouts"');
    expect(routes).toContain('"/agency/approvals"');
    const dash = read("src/features/agency/pages/AgencyDashboard.tsx");
    expect(dash).toContain("AgencyMoneyFlow");
    expect(dash).toContain("AgencyArrearsAgeing");
  });
  it("agency statements page leads with the one-pack-per-landlord view", () => {
    expect(read("src/features/agency/pages/AgencyStatements.tsx")).toContain("AgencyLandlordStatementPack");
  });
  it("payout RPCs accept the agency role and the catalogue is enforced by a trigger", () => {
    const m = read("supabase/migrations/20260909000037_agency_money_ageing_approvals.sql");
    expect(m).toMatch(/'manager','submanager','agency'/);
    expect(m).toContain("get_agency_client_money");
    expect(read("supabase/migrations/20260909000038_enforce_agency_charge_catalog.sql")).toContain("BEFORE INSERT ON public.invoice_line_items");
  });
  it("landlord statements read deductions by property, not by columns that do not exist", () => {
    const f = read("supabase/functions/generate-landlord-statement/index.ts");
    expect(f).toContain('.in("property_id", propIds)');
    expect(f).not.toContain("effective_date");
  });
});

describe("manager polish: owner payouts, ageing, error states", () => {
  const read = (p: string) => fs.readFileSync(path.join(process.cwd(), p), "utf8");
  it("manager has an Owner payouts menu item and route", () => {
    expect(read("src/shared/navigation/portalNavigation.ts")).toContain('href: "/payouts"');
    expect(read("src/app/routes.ts")).toContain('path: "/payouts", element: ManagerOwnerPayouts');
  });
  it("money hooks fall back to manager RPCs when there is no agency", () => {
    const h = read("src/features/agency/lib/useAgencyMoney.ts");
    expect(h).toContain("get_manager_client_money");
    expect(h).toContain("get_manager_arrears_ageing");
  });
  it("manager SQL wrappers share one core with the agency ones", () => {
    const m = read("supabase/migrations/20260909000037_agency_money_ageing_approvals.sql");
    expect(m).toContain("_client_money_core");
    expect(m).toContain("_arrears_ageing_core");
    expect(m).toContain("get_manager_client_money");
  });
  it("Statements and Contracts show an error state with retry", () => {
    expect(read("src/features/statements/pages/Statements.tsx")).toContain("ErrorState");
    expect(read("src/features/contracts/pages/ContractsContainer.tsx")).toContain("ErrorState");
  });
});

describe("manager approvals and quick actions", () => {
  const read = (p: string) => fs.readFileSync(path.join(process.cwd(), p), "utf8");
  it("manager has an Approvals page, route and menu item", () => {
    expect(read("src/app/routes.ts")).toContain('path: "/approvals", element: ManagerApprovals');
    expect(read("src/shared/navigation/portalNavigation.ts")).toContain('href: "/approvals"');
    expect(read("src/features/agency/lib/useAgencyMoney.ts")).toContain("get_manager_approvals_queue");
    expect(read("supabase/migrations/20260909000037_agency_money_ageing_approvals.sql")).toContain("_approvals_core");
  });
  it("quick actions do work: record payment, send reminders (confirmed), add tenant", () => {
    const q = read("src/features/dashboard/components/ManagerQuickActions.tsx");
    expect(q).toContain("send-overdue-notifications");
    expect(q).toContain("Record payment");
    expect(q).toContain("InviteTenantDialog");
    expect(q).toContain("AlertDialog");
  });
});

describe("manager governance: today strip, adjustment requests, manager evidence", () => {
  const read = (p: string) => fs.readFileSync(path.join(process.cwd(), p), "utf8");
  const sql = read("supabase/migrations/20260909000039_manager_today_adjustment_requests_evidence.sql");
  it("server: requests are staff-only, decisions and evidence review are owner-only", () => {
    expect(sql).toContain("You own this invoice: apply the adjustment directly");
    expect(sql).toContain("Only the account owner can decide adjustment requests");
    expect(sql).toContain("Only the account owner can review payment evidence");
    expect(sql).toContain("REVOKE INSERT, UPDATE, DELETE ON public.invoice_adjustment_requests");
    expect(sql).toContain("adjust_invoice_atomic(r.invoice_id");
  });
  it("server: Today strip covers collected, overdue, held, waiting and vacant", () => {
    for (const k of ["collected_today", "collected_month", "overdue_amount", "held_for_owners", "waiting_count", "vacant_units"]) expect(sql).toContain(k);
    expect(sql).toContain("Africa/Nairobi");
  });
  it("client: strip is mounted, approvals show both new queues, staff get request mode", () => {
    expect(read("src/features/dashboard/pages/Dashboard.tsx")).toContain("<TodayStrip />");
    const a = read("src/features/agency/pages/AgencyApprovals.tsx");
    expect(a).toContain("review_manager_payment_evidence_atomic");
    expect(a).toContain("decide_invoice_adjustment_request_atomic");
    expect(read("src/features/billing/components/InvoiceAdjustmentDialog.tsx")).toContain("request_invoice_adjustment_atomic");
    expect(read("src/features/payments/components/ManagerEvidenceDialog.tsx")).toContain("submit_manager_payment_evidence_atomic");
  });
  it("fees fall back to the property's management fee when no agency fee is set", () => {
    expect(read("supabase/migrations/20260909000037_agency_money_ageing_approvals.sql")).toContain("COALESCE(pl.agency_fee_value,0) > 0");
  });
});

describe("manager role homes and water billing fail visibly", () => {
  const read = (p: string) => fs.readFileSync(path.join(process.cwd(), p), "utf8");
  it("every role home and water billing shows an error state with retry", () => {
    for (const f of ["Accountant", "Leasing", "Maintenance", "Support"]) {
      expect(read(`src/features/dashboard/pages/${f}Dashboard.tsx`)).toContain("ErrorState");
    }
    expect(read("src/features/water/pages/WaterBilling.tsx")).toContain("ErrorState");
  });
});

describe("payout cap is net of fee and respects who collects", () => {
  it("payout requests are capped at collected minus fee and deductions, and refuse owner-collected properties", () => {
    const m = fs.readFileSync(path.join(process.cwd(), "supabase/migrations/20260909000037_agency_money_ageing_approvals.sql"), "utf8");
    expect(m).toContain("round(v_collected - v_fee - v_ded, 2)");
    expect(m).toContain("This owner collects rent directly for this property");
  });
});

describe("manager desk: failed queries are errors, approvals surface in attention, nav matches route guards", () => {
  const read = (p: string) => fs.readFileSync(path.join(process.cwd(), p), "utf8");
  it("dashboard stats never turn a failed query into a quiet zero", () => {
    const s = read("src/features/dashboard/lib/dashboardStats.ts");
    expect(s).toContain("if (r && r.error) throw r.error;");
    expect(s).toContain("if (propertiesError) throw propertiesError;");
    expect(s).not.toContain(".then((r) => r.count || 0)");
  });
  it("pending approvals join the attention queue", () => {
    expect(read("src/features/dashboard/lib/attentionItems.ts")).toContain("withApprovalsItem");
    expect(read("src/features/dashboard/pages/Dashboard.tsx")).toContain("withApprovalsItem(");
  });
  it("Reports in the sidebar carries the same permission the route requires", () => {
    expect(read("src/shared/navigation/portalNavigation.ts")).toContain('{ label: "Reports", href: "/reports", icon: BarChart3, permission: "view_invoices" }');
  });
});
