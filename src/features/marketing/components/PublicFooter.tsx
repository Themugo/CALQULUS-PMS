import { Link } from "react-router-dom";
import { BrandMark } from "@/shared/components/branding/BrandMark";
import { usePublicSiteConfig } from "@/features/marketing/hooks/usePublicSiteConfig";
import { DEFAULT_PUBLIC_SITE_CONFIG } from "@/features/marketing/publicSiteConfig";
import { PUBLIC_ROUTES } from "@/features/marketing/publicConfig";

export function PublicFooter() {
  const year = new Date().getFullYear();
  const { data } = usePublicSiteConfig();
  const config = data ?? DEFAULT_PUBLIC_SITE_CONFIG;
  return (
    <footer className="border-t border-[#D7E1EA] bg-white text-navy-deep">
      <div className="mx-auto flex max-w-[1480px] flex-col gap-5 px-3 py-5 sm:flex-row sm:items-center sm:justify-between sm:px-4 lg:px-6">
        <div className="min-w-0">
          <BrandMark size="sm" showWordmark lockup subtitleOverride="PROPERTY OPERATIONS" wordmarkOverride={config.brand.name} logoUrl={config.brand.logoUrl} fetchPriority="low" forcePlatform />
          <p className="mt-2 text-xs text-muted-foreground">Property operations access · {config.shell.footer.copyright.replace("{year}", String(year))}</p>
        </div>
        <nav aria-label="Footer" className="flex flex-wrap items-center gap-x-5 gap-y-2 text-sm font-medium text-muted-foreground">
          <Link to="/#portals" className="hover:text-primary">Workspaces</Link>
          <a href="mailto:enterprise@calqulusrms.com" className="hover:text-primary">Support</a>
          <Link to={PUBLIC_ROUTES.portalAccessSignUp} className="hover:text-primary">Request access</Link>
          <Link to={PUBLIC_ROUTES.legalPrivacy} className="hover:text-primary">Privacy</Link>
          <Link to={PUBLIC_ROUTES.legalTerms} className="hover:text-primary">Terms</Link>
        </nav>
      </div>
    </footer>
  );
}
