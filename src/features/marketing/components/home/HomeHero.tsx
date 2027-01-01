import { Link } from "react-router-dom";
import { ArrowRight } from "lucide-react";
import ridgeviewEstateHero from "@/assets/marketing/ridgeview-estate-nairobi-hero.webp";
import { PUBLIC_ROUTES } from "@/features/marketing/publicConfig";
import type { PublicSiteConfig } from "@/features/marketing/publicSiteConfig";
import { HOME_HERO, PUBLIC_WRAP } from "@/features/marketing/homeContent";
import { HomePreview } from "@/features/marketing/components/home/HomePreview";

const PRIMARY_CTA =
  "inline-flex h-12 w-full items-center justify-center gap-2 rounded-[10px] bg-[var(--public-mint)] px-[22px] text-[15px] font-bold text-[#04222E] shadow-[0_10px_26px_-10px_rgba(0,201,167,0.55)] transition-colors hover:bg-[#1AD6B6] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--public-mint)] focus-visible:ring-offset-2 focus-visible:ring-offset-[var(--public-navy)] sm:w-auto";

const SECONDARY_CTA =
  "inline-flex h-12 w-full items-center justify-center rounded-[10px] border border-white/40 px-5 text-[15px] font-semibold text-white transition-colors hover:border-white/70 hover:bg-white/10 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--public-mint)] focus-visible:ring-offset-2 focus-visible:ring-offset-[var(--public-navy)] sm:w-auto";

export function HomeHero({ hero }: { hero: PublicSiteConfig["hero"] }) {
  const configuredHero = hero.slides.find((slide) => slide?.enabled && (slide.image || slide.mobileImage));
  const desktopImage = configuredHero?.image || ridgeviewEstateHero;
  const mobileImage = configuredHero?.mobileImage || desktopImage;
  const imageAlt = configuredHero?.imageAltText || "";

  return (
    <section id="overview" className="relative isolate overflow-hidden bg-[var(--public-navy)] text-white">
      <div className="public-hero-photo">
        <img
          src={desktopImage}
          alt={imageAlt}
          width={1672}
          height={941}
          fetchPriority="high"
          decoding="async"
          onError={(event) => {
            event.currentTarget.onerror = null;
            event.currentTarget.src = ridgeviewEstateHero;
          }}
        />
      </div>
      <div className="public-hero-band" aria-hidden="true">
        <img
          src={mobileImage}
          alt=""
          fetchPriority="high"
          decoding="async"
          onError={(event) => {
            event.currentTarget.onerror = null;
            event.currentTarget.src = ridgeviewEstateHero;
          }}
        />
      </div>

      <div className={`${PUBLIC_WRAP} relative z-10`}>
        <div className="grid items-center gap-[34px] py-11 lg:min-h-[600px] lg:grid-cols-[minmax(0,520px)_minmax(0,1fr)] lg:gap-9 lg:pb-11 lg:pt-12">
          <div className="max-w-[560px] lg:max-w-none">
            <p className="flex items-center gap-2.5 text-xs font-semibold uppercase tracking-[0.16em] text-[var(--public-mint)]">
              <span aria-hidden="true" className="h-0.5 w-[18px] shrink-0 rounded-full bg-[var(--public-mint)]" />
              {HOME_HERO.eyebrow}
            </p>
            <h1 className="mt-3.5 text-balance font-heading text-[min(33px,calc((100vw_-_40px)/10.6))] font-semibold leading-[1.06] tracking-[-0.042em] sm:mt-[18px] sm:text-[44px] sm:leading-[1.05] lg:text-[48px]">
              {HOME_HERO.titleLead[0]}
              <br />
              {HOME_HERO.titleLead[1]}
              <br />
              <span className="text-[var(--public-mint)]">{HOME_HERO.titleAccent}</span>
            </h1>
            <p className="mt-3.5 max-w-[44ch] text-[15px] leading-[1.58] text-white/80 sm:mt-[18px] sm:text-base sm:leading-[1.62]">
              {HOME_HERO.lede}
            </p>
            <div className="mt-5 flex flex-col gap-2.5 sm:mt-7 sm:flex-row sm:flex-wrap sm:gap-3">
              <a href="#portals" className={PRIMARY_CTA}>
                {HOME_HERO.primaryCta}
                <ArrowRight className="h-[18px] w-[18px]" aria-hidden />
              </a>
              <Link to={PUBLIC_ROUTES.portalAccessSignUp} className={SECONDARY_CTA}>
                {HOME_HERO.secondaryCta}
              </Link>
            </div>
          </div>

          <HomePreview />
        </div>
      </div>
    </section>
  );
}
