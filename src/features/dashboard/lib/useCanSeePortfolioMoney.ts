import { useAuth } from "@/features/auth/AuthContext";

/** Staff restricted to assigned properties may not see portfolio-wide money. */
export function useCanSeePortfolioMoney() {
  const { isSubmanager, submanagerPermissions } = useAuth();
  return !isSubmanager || (!!submanagerPermissions?.can_view_invoices && !submanagerPermissions?.restrict_to_assigned_properties);
}
