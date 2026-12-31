import { useMemo } from "react";
import {
  ArrowLeft, ArrowRight, BarChart3, BriefcaseBusiness, Building2,
  House, ShieldCheck, UsersRound, Wallet,
} from "lucide-react";
import { Link, useLocation, useNavigate } from "react-router-dom";
import { BrandMark } from "@/shared/components/branding/BrandMark";
import { PublicShell } from "@/features/marketing/components/PublicShell";
import { usePublicSiteConfig } from "@/features/marketing/hooks/usePublicSiteConfig";
import { DEFAULT_PUBLIC_SITE_CONFIG, type PublicSitePortal } from "@/features/marketing/publicSiteConfig";
import { PUBLIC_ROUTES } from "@/features/marketing/publicConfig";
import { PROPERTY_IMAGES } from "@/features/marketing/propertyImages";
import { usePortalIdentity } from "@/core/product/PortalIdentityProvider";
import { PUBLIC_PORTALS, type PublicPortalId } from "@/core/product/portals";
import { Button } from "@/shared/components/ui/button";

const PORTAL_META = {
  agency: {
    icon: BriefcaseBusiness,
    accent: "#102D4D",
    features: ["Client portfolios", "Collections", "Agency reports"],
    signin: PUBLIC_ROUTES.agencyLogin,
    signup: PUBLIC_ROUTES.agencyLogin,
    signinLabel: "Enter Agency",
    signupLabel: "Enter Agency",
    fallbackImage: PROPERTY_IMAGES.commercial,
    description: "Manage client accounts, portfolios, property operations and collections from one agency workspace.",
  },
  manager: {
    icon: Building2,
    accent: "#8B2342",
    features: ["Properties & units", "Tenancies", "Maintenance"],
    signin: PUBLIC_ROUTES.managerSignIn,
    signup: PUBLIC_ROUTES.managerSignUp,
    signinLabel: "Enter Manager Desk",
    signupLabel: "Create manager account",
    fallbackImage: PROPERTY_IMAGES.office,
    description: "Run daily property operations, tenant relationships, leases, maintenance and service delivery.",
  },
  landlord: {
    icon: Wallet,
    accent: "#1769D2",
    features: ["Property performance", "Collections", "Statements & payouts"],
    signin: PUBLIC_ROUTES.landlordLogin,
    signup: PUBLIC_ROUTES.landlordLogin,
    signinLabel: "Enter Landlord View",
    signupLabel: "Enter Landlord View",
    fallbackImage: PROPERTY_IMAGES.residential,
    description: "Monitor property performance, rental income, collections, statements and owner payouts.",
  },
  tenant: {
    icon: House,
    accent: "#0D9488",
    features: ["Rent & payments", "Documents", "Service requests"],
    signin: PUBLIC_ROUTES.tenantLogin,
    signup: "/tenant/signup",
    signinLabel: "Enter Tenant Portal",
    signupLabel: "Create tenant account",
    fallbackImage: PROPERTY_IMAGES.residential,
    description: "Manage your tenancy, pay rent, view receipts and documents, and raise service requests.",
  },
} as const;

type PortalId = PublicPortalId;
type AccessMode = "signin" | "signup";

function PortalCard({ portal, mode, identities, configuredPortal }: {
  portal: PortalId;
  mode: AccessMode;
  identities: Record<PortalId, { primaryHex?: string; backgroundImageUrl?: string }>;
  configuredPortal?: PublicSitePortal;
}) {
  const meta = PORTAL_META[portal];
  const Icon = meta.icon;
  const href = mode === "signup" ? meta.signup : meta.signin;
  const actionLabel = mode === "signup" ? meta.signupLabel : meta.signinLabel;
  const accent = identities[portal]?.primaryHex || meta.accent;
  const image = identities[portal]?.backgroundImageUrl || configuredPortal?.image || meta.fallbackImage;
  const title = ({ agency: "Agency", manager: "Property Manager", landlord: "Landlord", tenant: "Tenant" } as const)[portal];
  const description = configuredPortal?.description || meta.description;

  return (
    <article
      className="group flex min-w-0 flex-col overflow-hidden rounded-[20px] border border-slate-200 bg-white shadow-[0_10px_28px_rgba(15,38,66,0.08)] transition duration-200 hover:-translate-y-0.5 hover:shadow-[0_16px_36px_rgba(15,38,66,0.13)]"
    >
      <div className="relative h-[116px] overflow-hidden sm:h-[128px] lg:h-[112px] xl:h-[126px]">
        <img src={image} alt="" loading="lazy" decoding="async" className="h-full w-full object-cover transition duration-500 group-hover:scale-[1.035]" />
        <div className="absolute inset-0 bg-gradient-to-t from-slate-950/55 via-slate-950/5 to-transparent" />
        <span className="absolute bottom-3 left-3 inline-flex h-9 w-9 items-center justify-center rounded-xl border border-white/45 bg-white/95 shadow-md" style={{ color: accent }}>
          <Icon className="h-[18px] w-[18px]" aria-hidden />
        </span>
        <span className="absolute right-3 top-3 rounded-full border border-white/35 bg-slate-950/35 px-2.5 py-1 text-[9px] font-bold tracking-[0.14em] text-white backdrop-blur-sm">WORKSPACE</span>
      </div>
      <div className="flex flex-1 flex-col p-3.5 sm:p-4">
        <p className="text-[9px] font-extrabold tracking-[0.17em]" style={{ color: accent }}>{portal === "manager" ? "PROPERTY OPERATIONS" : portal.toUpperCase()}</p>
        <h2 className="mt-1 font-heading text-[17px] font-bold leading-tight tracking-[-0.025em] text-[#102D49] sm:text-lg">{title}</h2>
        <p className="mt-1.5 min-h-[58px] text-[12px] leading-[1.45] text-slate-600 sm:text-[13px]">{description}</p>
        <div className="mt-3 flex flex-1 flex-wrap content-start gap-1.5">
          {meta.features.map((feature) => (
            <span key={feature} className="rounded-full border px-2 py-1 text-[9px] font-semibold leading-none" style={{ borderColor: `${accent}25`, backgroundColor: `${accent}0A`, color: accent }}>{feature}</span>
          ))}
        </div>
        <Button asChild className="mt-4 h-10 w-full rounded-xl text-[12px] font-bold text-white shadow-sm transition hover:brightness-110" style={{ backgroundColor: accent }}>
          <Link to={href}>{actionLabel}<ArrowRight className="ml-1.5 h-3.5 w-3.5" aria-hidden /></Link>
        </Button>
      </div>
    </article>
  );
}

export default function PortalAccessPage() {
  const navigate = useNavigate();
  const location = useLocation();
  const { data } = usePublicSiteConfig();
  const { identities } = usePortalIdentity();
  const config = data ?? DEFAULT_PUBLIC_SITE_CONFIG;
  const mode: AccessMode = new URLSearchParams(location.search).get("mode") === "signup" ? "signup" : "signin";

  // Public access exposes customer workspaces only. Platform Admin is restricted to its own URL.
  const configuredPortals = useMemo(() => config.portals.filter((portal) => portal.enabled), [config.portals]);
  const portalOrder = PUBLIC_PORTALS;
  const portalConfigById = useMemo(() => {
    const map = new Map<PublicSitePortal["id"], PublicSitePortal>();
    configuredPortals.forEach((portal) => map.set(portal.id, portal));
    return map;
  }, [configuredPortals]);
  const goBack = () => window.history.length > 1 ? navigate(-1) : navigate(PUBLIC_ROUTES.home);

  return (
    <PublicShell>
      <section className="relative min-h-[calc(100svh-66px)] overflow-hidden bg-[linear-gradient(180deg,#F3F7FC_0%,#FFFFFF_52%,#F5F8FC_100%)] py-4 sm:py-5 lg:py-6">
        <div className="pointer-events-none absolute inset-0 bg-[radial-gradient(ellipse_at_12%_0%,rgba(23,105,210,0.07),transparent_32%),radial-gradient(ellipse_at_90%_10%,rgba(112,67,184,0.055),transparent_28%)]" aria-hidden />
        <div className="relative mx-auto flex w-full max-w-[1500px] flex-col px-3 sm:px-5 lg:px-7">
          <div className="flex items-center justify-between gap-3">
            <button type="button" onClick={goBack} className="inline-flex min-h-9 items-center gap-2 rounded-full border border-slate-200 bg-white/90 px-3 py-1.5 text-[12px] font-semibold text-slate-700 shadow-sm transition hover:border-slate-300 hover:text-[#102D49] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#1769D2]/40">
              <ArrowLeft className="h-4 w-4" aria-hidden /> Back
            </button>
            <Button asChild variant="outline" className="min-h-9 rounded-full border-slate-200 bg-white/90 px-4 text-[12px] text-slate-700 hover:text-[#102D49]">
              <Link to={PUBLIC_ROUTES.home}>Home</Link>
            </Button>
          </div>

          <div className="mx-auto max-w-3xl pt-3 text-center sm:pt-4">
            <BrandMark size="sm" showWordmark className="mx-auto w-fit" />
            <div className="mt-2 inline-flex items-center gap-2 rounded-full border border-slate-200 bg-white/85 px-3 py-1 text-[9px] font-extrabold tracking-[0.2em] text-[#1769D2] shadow-sm">
              <ShieldCheck className="h-3.5 w-3.5" aria-hidden /> SECURE WORKSPACE ACCESS
            </div>
            <h1 className="mt-2 font-heading text-[clamp(1.7rem,3vw,2.45rem)] font-bold leading-[1.04] tracking-[-0.045em] text-[#102D49]">
              {mode === "signup" ? "Choose your CALQULUS workspace." : "One platform. Four dedicated workspaces."}
            </h1>
            <p className="mx-auto mt-1.5 max-w-2xl text-[13px] leading-5 text-slate-600 sm:text-sm">
              {mode === "signup" ? "Select the workspace that matches your role and continue securely." : "Direct access for every stakeholder across the property lifecycle."}
            </p>
          </div>

          <div className="mx-auto mt-4 grid w-full max-w-[1400px] grid-cols-1 gap-3 sm:grid-cols-2 xl:grid-cols-4">
            {portalOrder.map((id) => {
              return (
                <PortalCard
                  key={id}
                  portal={id}
                  mode={mode}
                  identities={identities as Record<PortalId, { primaryHex?: string; backgroundImageUrl?: string }>}
                  configuredPortal={portalConfigById.get(id as PublicSitePortal["id"])}
                />
              );
            })}
          </div>

          <div className="mx-auto mt-4 flex max-w-4xl flex-wrap items-center justify-center gap-x-4 gap-y-1 rounded-xl border border-slate-200/80 bg-white/75 px-4 py-2.5 text-center text-[10px] font-medium text-slate-500 shadow-sm sm:text-[11px]">
            <span className="inline-flex items-center gap-1.5"><ShieldCheck className="h-3.5 w-3.5 text-emerald-600" aria-hidden /> Role-based access</span>
            <span className="hidden text-slate-300 sm:inline">•</span>
            <span className="inline-flex items-center gap-1.5"><UsersRound className="h-3.5 w-3.5 text-[#1769D2]" aria-hidden /> Separate stakeholder workspaces</span>
            <span className="hidden text-slate-300 sm:inline">•</span>
            <span className="inline-flex items-center gap-1.5"><BarChart3 className="h-3.5 w-3.5 text-[#7043B8]" aria-hidden /> Connected property operations</span>
          </div>
        </div>
      </section>
    </PublicShell>
  );
}
