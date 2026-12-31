import type { CSSProperties } from "react";
import { Link } from "react-router-dom";
import { ArrowRight, Briefcase, ChevronRight, Home, LayoutDashboard, TrendingUp, type LucideIcon } from "lucide-react";
import narobiEstateHero from "@/assets/marketing/narobi-estate-agency-hero.webp";
import ridgeviewEstateHero from "@/assets/marketing/ridgeview-estate-nairobi-hero.webp";
import { PROPERTY_IMAGES } from "@/features/marketing/propertyImages";
import type { PublicSiteConfig } from "@/features/marketing/publicSiteConfig";
import { PUBLIC_EYEBROW, PUBLIC_WRAP, WORKSPACE_SECTION } from "@/features/marketing/homeContent";
import { CALQULUS_PORTAL_ACCENT } from "@/shared/theme/tokens";

const ROLE_ICON: Record<string, LucideIcon> = {
  agency: Briefcase,
  manager: LayoutDashboard,
  landlord: TrendingUp,
  tenant: Home,
};

const ROLE_ACCENT: Record<string, string> = {
  agency: CALQULUS_PORTAL_ACCENT.agency.hex,
  manager: CALQULUS_PORTAL_ACCENT.manager.hex,
  landlord: CALQULUS_PORTAL_ACCENT.landlord.hex,
  tenant: CALQULUS_PORTAL_ACCENT.tenant.hex,
};

const FALLBACK_IMAGE: Record<string, string> = {
  agency: narobiEstateHero,
  manager: PROPERTY_IMAGES.commercial,
  landlord: PROPERTY_IMAGES.office,
  tenant: PROPERTY_IMAGES.residential,
};

// The bundled estate/office illustrations carry rendered signage; crop it out
// of the card frame until licensed photography replaces them.
function cardImageCrop(id: string, image: string): CSSProperties | undefined {
  if (id === "agency" && (image === narobiEstateHero || image === ridgeviewEstateHero)) {
    return { transform: "scale(1.55)", transformOrigin: "0% 55%" };
  }
  if (id === "landlord" && image === PROPERTY_IMAGES.office) {
    return { transform: "scale(1.7)", transformOrigin: "50% 0%" };
  }
  return undefined;
}

function roleLabel(title: string) {
  return title.replace(/\s*Portal$/i, "");
}

export function WorkspaceGrid({ items }: { items: PublicSiteConfig["portals"] }) {
  const visible = items.filter((item) => item?.enabled);

  return (
    <section id="portals" className="scroll-mt-20 bg-[var(--public-porcelain)] py-[42px] sm:py-14 lg:pb-[74px] lg:pt-[72px]">
      <div className={PUBLIC_WRAP}>
        <div className="mb-[18px] flex flex-col gap-2.5 sm:mb-6 lg:mb-[26px] lg:flex-row lg:items-end lg:justify-between lg:gap-10">
          <div>
            <p className={`${PUBLIC_EYEBROW} text-[var(--public-teal-ink)]`}>
              <span aria-hidden="true" className="h-0.5 w-[18px] shrink-0 rounded-full bg-[var(--public-teal)]" />
              {WORKSPACE_SECTION.eyebrow}
            </p>
            <h2 className="mt-2.5 text-balance font-heading text-[26px] font-semibold leading-[1.1] tracking-[-0.032em] text-[var(--public-navy)] sm:text-[30px] lg:mt-3 lg:text-[34px]">
              {WORKSPACE_SECTION.title}
            </h2>
          </div>
          <p className="max-w-[280px] text-sm leading-[1.55] text-[var(--public-muted)] sm:text-[14.5px] lg:pb-1">
            {WORKSPACE_SECTION.note}
          </p>
        </div>

        <div className="grid grid-cols-1 gap-2.5 sm:grid-cols-2 sm:gap-[18px] lg:grid-cols-4 lg:gap-5">
          {visible.map((item) => {
            const label = roleLabel(item.title);
            const Icon = ROLE_ICON[item.id] ?? Briefcase;
            const accent = ROLE_ACCENT[item.id] ?? "var(--public-navy)";
            const fallbackImage = FALLBACK_IMAGE[item.id] ?? PROPERTY_IMAGES.residential;
            const image = item.image || fallbackImage;
            const crop = cardImageCrop(item.id, image);

            return (
              <Link
                key={item.id}
                to={item.href}
                aria-label={`${label} sign in`}
                className="group flex min-w-0 flex-row items-center gap-3 rounded-xl border border-[var(--public-line)] bg-[var(--public-white)] p-2.5 pr-3 shadow-[0_1px_2px_rgba(8,31,48,0.04)] transition-[transform,box-shadow,border-color] duration-200 hover:border-[#C7D6DE] hover:shadow-[0_16px_34px_-14px_rgba(8,31,48,0.22)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--public-teal)] focus-visible:ring-offset-2 focus-visible:ring-offset-[var(--public-porcelain)] motion-safe:hover:-translate-y-0.5 sm:flex-col sm:items-stretch sm:gap-0 sm:rounded-[14px] sm:p-0"
              >
                <div className="relative h-[76px] w-[76px] flex-none overflow-hidden rounded-[10px] bg-[#DCE6EB] sm:h-[164px] sm:w-full sm:rounded-none">
                  <img
                    src={image}
                    alt={item.imageAltText || `${label} property workspace`}
                    width={960}
                    height={640}
                    loading="lazy"
                    decoding="async"
                    style={crop}
                    onError={(event) => {
                      event.currentTarget.onerror = null;
                      event.currentTarget.src = fallbackImage;
                      event.currentTarget.style.transform = "";
                      event.currentTarget.style.transformOrigin = "";
                    }}
                    className="h-full w-full object-cover"
                  />
                  <div
                    className="absolute inset-0 hidden bg-[linear-gradient(180deg,rgba(8,31,48,0.04)_40%,rgba(8,31,48,0.42)_100%)] sm:block"
                    aria-hidden="true"
                  />
                  <span
                    className="absolute bottom-3.5 left-4 z-[1] hidden h-[38px] w-[38px] place-items-center rounded-[10px] bg-white shadow-[0_8px_18px_-6px_rgba(8,31,48,0.35)] sm:grid"
                    style={{ color: accent }}
                    aria-hidden="true"
                  >
                    <Icon className="h-[19px] w-[19px]" />
                  </span>
                </div>

                <div className="min-w-0 flex-1 sm:flex sm:flex-col sm:px-[18px] sm:pt-4">
                  <h3 className="truncate font-heading text-base font-semibold tracking-[-0.015em] text-[var(--public-navy)] sm:text-[19px] sm:tracking-[-0.022em]">
                    {label}
                  </h3>
                  <p className="mt-0.5 line-clamp-2 text-[13px] leading-[1.45] text-[var(--public-muted)] sm:mt-1.5 sm:text-sm sm:leading-[1.5]">
                    {item.description}
                  </p>
                </div>

                <span className="hidden h-11 items-center justify-center gap-2 rounded-[10px] bg-[var(--public-navy)] px-4 text-sm font-semibold text-white transition-colors group-hover:bg-[var(--public-navy-700)] sm:mx-[18px] sm:mb-[18px] sm:mt-auto sm:flex">
                  {WORKSPACE_SECTION.cardCta}
                  <ArrowRight className="h-4 w-4 transition-transform group-hover:translate-x-0.5" aria-hidden />
                </span>
                <span
                  className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full border border-[#D7E2E8] text-[#4C6072] sm:hidden"
                  aria-hidden="true"
                >
                  <ChevronRight className="h-[15px] w-[15px]" />
                </span>
              </Link>
            );
          })}
        </div>

        <p className="mt-3.5 text-xs text-[#67798A] sm:mt-[18px] sm:text-[12.5px]">{WORKSPACE_SECTION.invitationNote}</p>
      </div>
    </section>
  );
}
