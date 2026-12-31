import { Link, useLocation } from "react-router-dom";
import { BrandMark } from "@/shared/components/branding/BrandMark";
import { publicHomeHref } from "@/features/marketing/publicConfig";
import { usePublicSiteConfig } from "@/features/marketing/hooks/usePublicSiteConfig";
import { DEFAULT_PUBLIC_SITE_CONFIG } from "@/features/marketing/publicSiteConfig";
import { FOOTER_COPY, PUBLIC_WRAP } from "@/features/marketing/homeContent";

const FOOTER_LINK =
  "rounded-sm text-[13.5px] text-[var(--public-on-navy-soft)] transition-colors hover:text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--public-mint)] focus-visible:ring-offset-2 focus-visible:ring-offset-[var(--public-navy)]";

export function PublicFooter() {
  const year = new Date().getFullYear();
  const { pathname } = useLocation();
  const homeHref = publicHomeHref(pathname);
  const { data } = usePublicSiteConfig();
  const config = data ?? DEFAULT_PUBLIC_SITE_CONFIG;

  return (
    <footer className="bg-[var(--public-navy)] text-white">
      <div className={`${PUBLIC_WRAP} pb-[18px] pt-6 sm:pb-5 sm:pt-[26px]`}>
        <div className="flex flex-col gap-[18px] sm:flex-row sm:items-start sm:justify-between sm:gap-8">
          <div className="min-w-0">
            <div className="flex items-center gap-2.5">
              <BrandMark
                size="xs"
                subtitle=""
                wordmarkOverride={config.brand.name}
                logoUrl={config.brand.logoUrl}
                fetchPriority="low"
                forcePlatform
                imgClassName="h-[26px] w-[26px]"
              />
              <span className="font-heading text-[15px] font-bold leading-none tracking-[0.06em]">{config.brand.name}</span>
            </div>
            <p className="mt-2 max-w-[46ch] text-[12.5px] leading-[1.55] text-[var(--public-on-navy-soft)]">
              {FOOTER_COPY.description}
            </p>
          </div>

          <nav aria-label="Footer" className="flex flex-wrap gap-x-[26px] gap-y-2.5 pt-0 sm:pt-1.5">
            {FOOTER_COPY.links.map((link) =>
              link.href.startsWith("mailto:") ? (
                <a key={link.id} href={link.href} className={FOOTER_LINK}>
                  {link.label}
                </a>
              ) : (
                <Link
                  key={link.id}
                  to={link.href === "/#portals" ? `${homeHref}#portals` : link.href}
                  className={FOOTER_LINK}
                >
                  {link.label}
                </Link>
              ),
            )}
          </nav>
        </div>

        <p className="mt-5 border-t border-white/15 pt-3.5 text-xs text-[#8FA8BA]">
          {config.shell.footer.copyright.replace("{year}", String(year))}
        </p>
      </div>
    </footer>
  );
}
