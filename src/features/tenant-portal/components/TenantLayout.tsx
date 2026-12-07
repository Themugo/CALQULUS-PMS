import { type ReactNode } from "react";
import { Link, Navigate } from "react-router-dom";
import { useAuth } from "@/features/auth/AuthContext";
import TenantNotificationBell from "@/features/tenant-portal/components/TenantNotificationBell";
import { isDevAccessEnabled } from "@/features/auth/lib/devAccess";
import { PortalDeskLoading, PortalDeskShell } from "@/shared/components/workspace";
import { portalSurfaceProps } from "@/core/design";
import { TENANT_LOGIN, TENANT_OPS_ROUTES, TENANT_ROUTES } from "@/features/tenant-portal/lib/tenantPaths";
import { isTenantNavActive, TENANT_MOBILE_NAV, TENANT_NAV_GROUPS } from "@/shared/navigation/portalNavigation";
interface TenantLayoutProps { children: ReactNode; title: string; description?: string; actions?: ReactNode; hideHeader?: boolean; }

export default function TenantLayout({ children, title, description, actions, hideHeader = false }: TenantLayoutProps) {
  const { user, userRole, signOut, loading } = useAuth();
  if (loading) return <PortalDeskLoading />;
  if (!isDevAccessEnabled() && (!user || userRole?.role !== "tenant")) return <Navigate to={TENANT_LOGIN} replace />;

  return (
    <PortalDeskShell
      title={title}
      description={description}
      actions={actions}
      portalLabel="Tenant"
      navLabel="Tenant"
      navGroups={TENANT_NAV_GROUPS}
      mobileNav={TENANT_MOBILE_NAV}
      mobileNavMode="all"
      sidebarVariant="navy"
      sidebarSupport={
        <div className="mb-3 rounded-xl border border-white/10 bg-white/[0.06] p-3">
          <p className="text-sm font-semibold text-white">Need help?</p>
          <p className="mt-1 text-[11px] leading-relaxed text-slate-300">Message your property manager or review your tenant conversations.</p>
          <Link to={TENANT_OPS_ROUTES.inbox} className="mt-2 inline-flex min-h-9 w-full items-center justify-center rounded-lg border border-[var(--portal-accent)]/40 bg-[var(--portal-accent)]/10 px-3 text-xs font-semibold text-white transition hover:bg-[var(--portal-accent)]/20">Open inbox</Link>
        </div>
      }
      userEmail={user?.email}
      onSignOut={() => void signOut()}
      homeHref={TENANT_ROUTES.dashboard}
      profileHref={TENANT_ROUTES.profile}
      hideHeader={hideHeader}
      sidebarWidthClass="w-56"
      sidebarOffsetClass="lg:ml-56"
      mobileContentPadding="pb-24 md:pb-8"
      headerRight={user ? <TenantNotificationBell /> : null}
      {...portalSurfaceProps("tenant")}
    >
      {children}
    </PortalDeskShell>
  );
}
