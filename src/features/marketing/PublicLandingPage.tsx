import { useLocation } from "react-router-dom";
import { PublicPricing } from "@/features/marketing/components/PublicPricing";
import { PublicShell } from "@/features/marketing/components/PublicShell";
import { usePublicTiers } from "@/features/marketing/hooks/usePublicTiers";
import { usePublicSiteConfig } from "@/features/marketing/hooks/usePublicSiteConfig";
import { PUBLIC_ROUTES } from "@/features/marketing/publicConfig";
import { DEFAULT_PUBLIC_SITE_CONFIG } from "@/features/marketing/publicSiteConfig";
import { HomeHero } from "@/features/marketing/components/home/HomeHero";
import { WorkspaceGrid } from "@/features/marketing/components/home/WorkspaceGrid";
import { CoreOperations } from "@/features/marketing/components/home/CoreOperations";

const CONTAINER = "mx-auto w-full max-w-[1480px] px-3 sm:px-4 lg:px-6";
const EYEBROW = "font-heading text-[13px] font-semibold tracking-[0.02em] text-primary";

function HomeView() {
  const { data } = usePublicSiteConfig();
  const config = data ?? DEFAULT_PUBLIC_SITE_CONFIG;
  return (
    <div className="bg-[var(--public-white)]">
      <HomeHero hero={config.hero} />
      <WorkspaceGrid items={config.portals} />
      <CoreOperations />
    </div>
  );
}

function PricingView() {
  const { data: tiers = [] } = usePublicTiers();
  return (
    <section className={`${CONTAINER} py-10 sm:py-12`}>
      <div className="mb-6 max-w-2xl">
        <p className={EYEBROW}>Pricing</p>
        <h1 className="mt-1 text-balance font-heading text-3xl font-semibold tracking-tight text-navy-deep sm:text-4xl">
          Simple pricing for property operations.
        </h1>
        <p className="mt-1 text-sm leading-6 text-muted-foreground">
          Published rates in Kenyan shillings, with custom options for larger portfolios.
        </p>
      </div>
      <PublicPricing tiers={tiers} />
    </section>
  );
}

export function PublicLandingPage() {
  const { pathname } = useLocation();
  const isPricing = pathname === PUBLIC_ROUTES.pricing;
  return <PublicShell>{isPricing ? <PricingView /> : <HomeView />}</PublicShell>;
}

export default PublicLandingPage;
