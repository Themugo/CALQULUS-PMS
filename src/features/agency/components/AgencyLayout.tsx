import { type ReactNode } from "react";
import { Navigate } from "react-router-dom";
import { useAuth } from "@/features/auth/AuthContext";
import { isDevAccessEnabled } from "@/features/auth/lib/devAccess";
import { DeskEmbedProvider } from "@/shared/components/layout/DeskEmbed";
import { PortalDeskLoading, PortalDeskShell } from "@/shared/components/workspace";
import { portalSurfaceProps } from "@/core/design";
import { useAgencyPortfolio } from "@/features/agency/lib/useAgencyPortfolio";
import { agencyClientPath } from "@/features/agency/lib/agencyPaths";
import { Handshake, Headset } from "lucide-react";
import { Link } from "react-router-dom";
import { AGENCY_LOGIN, AGENCY_ROUTES } from "@/features/agency/lib/agencyPaths";
import { AGENCY_NAV_GROUPS, AGENCY_MOBILE_NAV, isAgencyNavActive } from "@/shared/navigation/portalNavigation";
interface AgencyLayoutProps { children: ReactNode; title: string; description?: string; actions?: ReactNode; }

export default function AgencyLayout({ children, title, description, actions }: AgencyLayoutProps) {
  const { user, userRole, signOut, loading } = useAuth();
  const { data: portfolio } = useAgencyPortfolio();
  if (loading) return <PortalDeskLoading />;
  if (!isDevAccessEnabled() && (!user || userRole?.role !== "agency")) return <Navigate to={AGENCY_LOGIN} replace />;

  const landlordNav = (portfolio?.clients ?? [])
    .filter((client) => client.id && !client.id.startsWith("pending:"))
    .slice(0, 14)
    .map((client) => ({ label: client.name, href: agencyClientPath(client.id), icon: Handshake }));
  const agencyNav = landlordNav.length
    ? [
        ...AGENCY_NAV_GROUPS,
        { label: "Landlord book", items: landlordNav },
      ]
    : AGENCY_NAV_GROUPS;

  return (
    <DeskEmbedProvider recordsHome={AGENCY_ROUTES.portfolio} propertyBase="/agency/properties">
      <PortalDeskShell
        title={title}
        description={description}
        actions={actions}
        portalLabel="Agency"
        navLabel="Agency"
        navGroups={agencyNav}
        mobileNav={AGENCY_MOBILE_NAV}
        userEmail={user?.email}
        onSignOut={() => void signOut()}
        homeHref={AGENCY_ROUTES.dashboard}
        settingsHref={AGENCY_ROUTES.settings}
        showHistoryNav
        isActive={isAgencyNavActive}
        sidebarVariant="navy"
        sidebarWidthClass="w-60"
        sidebarOffsetClass="lg:ml-60"
        mobileContentPadding="pb-24 md:pb-8"
        sidebarSupport={
          <div className="mb-3 rounded-xl border border-white/10 bg-white/[0.06] p-3">
            <p className="text-sm font-semibold text-white">Need assistance?</p>
            <p className="mt-1 text-[11px] leading-relaxed text-slate-300">Get help with your agency workspace and portfolio operations.</p>
            <Link to={AGENCY_ROUTES.settings} className="mt-2 inline-flex min-h-9 w-full items-center justify-center gap-2 rounded-lg border border-[var(--portal-accent)]/40 bg-[var(--portal-accent)]/10 px-3 text-xs font-semibold text-white transition hover:bg-[var(--portal-accent)]/20">
              <Headset className="h-3.5 w-3.5" aria-hidden /> Agency support
            </Link>
          </div>
        }
        {...portalSurfaceProps("agency")}
      >
        {children}
      </PortalDeskShell>
    </DeskEmbedProvider>
  );
}
