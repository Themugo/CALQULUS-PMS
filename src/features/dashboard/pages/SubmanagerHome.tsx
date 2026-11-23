import { lazy, Suspense } from "react";
import { useAuth } from "@/features/auth/AuthContext";
import { staffHomeFor } from "@/features/dashboard/lib/staffHome";
import { DashboardLoadingSkeleton } from "@/features/dashboard/components/DashboardLoadingSkeleton";

const Dashboard = lazy(() => import("@/features/dashboard/pages/Dashboard"));
const AccountantDashboard = lazy(() => import("@/features/dashboard/pages/AccountantDashboard"));
const LeasingDashboard = lazy(() => import("@/features/dashboard/pages/LeasingDashboard"));
const MaintenanceDashboard = lazy(() => import("@/features/dashboard/pages/MaintenanceDashboard"));
const SupportDashboard = lazy(() => import("@/features/dashboard/pages/SupportDashboard"));

/** The sub-manager's "/" : the home that matches their permissions, else the full dashboard. */
export default function SubmanagerHome() {
  const { submanagerPermissions } = useAuth();
  const home = staffHomeFor(submanagerPermissions);
  return (
    <Suspense fallback={<DashboardLoadingSkeleton />}>
      {home === "accountant" ? <AccountantDashboard />
        : home === "leasing" ? <LeasingDashboard />
        : home === "maintenance" ? <MaintenanceDashboard />
        : home === "support" ? <SupportDashboard />
        : <Dashboard />}
    </Suspense>
  );
}
