import type { SubmanagerPermissions } from "@/features/auth/AuthContext";

export type StaffHome = "accountant" | "leasing" | "maintenance" | "support" | "full";

/**
 * Sub-managers carry permission flags, not a named role. A narrow profile lands on the
 * home that matches it; anyone with a broader mix keeps the full dashboard.
 */
export function staffHomeFor(p: SubmanagerPermissions | null | undefined): StaffHome {
  if (!p) return "full";
  const money = p.can_view_invoices || p.can_record_payments || p.can_create_invoices;
  const leasing = p.can_view_leases || p.can_edit_tenants;
  const maintenance = p.can_manage_maintenance || p.can_view_maintenance;
  const active = [money, leasing, maintenance].filter(Boolean).length;
  if (active === 1) return money ? "accountant" : leasing ? "leasing" : "maintenance";
  if (active === 0 && (p.can_view_tenants || p.can_send_notices || p.can_approve_moveouts)) return "support";
  return "full";
}

export const STAFF_HOME_PATH: Record<Exclude<StaffHome, "full">, string> = {
  accountant: "/dashboard/accountant",
  leasing: "/dashboard/leasing",
  maintenance: "/dashboard/maintenance",
  support: "/dashboard/support",
};
