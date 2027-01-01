import { useState } from "react";
import { Link, useLocation } from "react-router-dom";
import { Menu } from "lucide-react";
import { BrandMark } from "@/shared/components/branding/BrandMark";
import { Sheet, SheetContent, SheetHeader, SheetTitle, SheetDescription } from "@/shared/components/ui/sheet";
import { PUBLIC_ROUTES, publicHomeHref } from "@/features/marketing/publicConfig";
import { usePublicSiteConfig } from "@/features/marketing/hooks/usePublicSiteConfig";
import { useLocationHash } from "@/features/marketing/hooks/useLocationHash";
import { DEFAULT_PUBLIC_SITE_CONFIG } from "@/features/marketing/publicSiteConfig";

const FOCUS = "focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[var(--public-teal)] focus-visible:ring-offset-2 focus-visible:ring-offset-[var(--public-white)]";
const NAV_ITEM = "relative inline-flex min-h-10 items-center px-1 text-sm font-medium text-[#3F5465] transition-colors hover:text-[var(--public-ink)]";
const NAV_ACTIVE = "font-semibold text-[var(--public-navy)]";
const SIGN_IN = `hidden h-10 items-center rounded-[10px] border border-[#CBD9E1] bg-[var(--public-white)] px-4 text-sm font-semibold text-[var(--public-ink)] transition-colors hover:border-[var(--public-navy-600)] sm:inline-flex ${FOCUS}`;
const REQUEST_ACCESS = `inline-flex h-9 items-center whitespace-nowrap rounded-[9px] bg-[var(--public-navy)] px-3 text-[13px] font-semibold text-white transition-colors hover:bg-[var(--public-navy-700)] sm:h-10 sm:rounded-[10px] sm:px-4 sm:text-sm ${FOCUS}`;
const MENU_BUTTON = `inline-flex h-9 w-9 items-center justify-center rounded-[9px] border border-[#CBD9E1] bg-[var(--public-white)] text-[var(--public-navy)] sm:h-10 sm:w-10 sm:rounded-[10px] ${FOCUS}`;

const NAV_ITEMS = [
  { id: "home", label: "Overview", href: PUBLIC_ROUTES.home },
  { id: "workspaces", label: "Workspaces", href: "/#portals" },
  { id: "pricing", label: "Plans", href: PUBLIC_ROUTES.pricing },
  { id: "support", label: "Support", href: "mailto:enterprise@calqulusrms.com" },
] as const;

function navLinkClass(active: boolean) {
  return `${NAV_ITEM} ${active ? NAV_ACTIVE : ""} ${FOCUS}`;
}

function HeaderLink({
  href,
  label,
  active,
  onClick,
  className,
}: {
  href: string;
  label: string;
  active: boolean;
  onClick?: () => void;
  className?: string;
}) {
  const content = (
    <>
      {label}
      {active ? (
        <span aria-hidden="true" className="absolute inset-x-0 -bottom-0.5 h-0.5 rounded-full bg-[var(--public-teal)]" />
      ) : null}
    </>
  );
  const shared = {
    onClick,
    className: className ? `${navLinkClass(active)} ${className}` : navLinkClass(active),
    "aria-current": active ? ("page" as const) : undefined,
  };

  if (href.startsWith("#")) {
    return (
      <a href={href} {...shared}>
        {content}
      </a>
    );
  }
  if (/^(https?:\/\/|mailto:|tel:)/i.test(href)) {
    const external = /^https?:\/\//i.test(href);
    return (
      <a href={href} target={external ? "_blank" : undefined} rel={external ? "noreferrer" : undefined} {...shared}>
        {content}
      </a>
    );
  }
  return (
    <Link to={href} {...shared}>
      {content}
    </Link>
  );
}

export function PublicHeader() {
  const [open, setOpen] = useState(false);
  const { pathname } = useLocation();
  const hash = useLocationHash();
  const { data } = usePublicSiteConfig();
  const config = data ?? DEFAULT_PUBLIC_SITE_CONFIG;

  const homeHref = publicHomeHref(pathname);
  const navItems = NAV_ITEMS.map((item) => {
    if (item.id === "home") return { ...item, href: homeHref };
    if (item.id === "workspaces") return { ...item, href: `${homeHref}#portals` };
    return item;
  });

  const isActive = (id: string) => {
    if (id === "home") return pathname === homeHref && hash !== "#portals";
    if (id === "workspaces") return pathname === homeHref && hash === "#portals";
    if (id === "pricing") return pathname === PUBLIC_ROUTES.pricing;
    return false;
  };

  return (
    <header className="sticky top-0 z-40 border-b border-[var(--public-line)] bg-[var(--public-white)]/95 pt-[env(safe-area-inset-top)] text-[var(--public-ink)] backdrop-blur">
      <div className="mx-auto flex h-[58px] w-full max-w-[1216px] items-center justify-between gap-2 px-4 min-[360px]:gap-3 min-[360px]:px-5 sm:h-16 sm:gap-6 sm:px-7 lg:px-8">
        <Link
          to={homeHref}
          aria-label={`${config.brand.name} home`}
          className={`flex min-w-0 items-center gap-2 rounded-lg min-[360px]:gap-2.5 ${FOCUS}`}
        >
          <BrandMark
            size="nav"
            subtitle=""
            wordmarkOverride={config.brand.name}
            logoUrl={config.brand.logoUrl}
            fetchPriority="high"
            forcePlatform
            imgClassName="h-6 w-6 min-[360px]:h-7 min-[360px]:w-7 sm:h-8 sm:w-8"
          />
          <span className="flex min-w-0 flex-col">
            <span className="truncate font-heading text-[15px] font-bold leading-none tracking-[0.01em] text-[var(--public-navy)] min-[360px]:text-base sm:text-lg">
              {config.brand.name}
            </span>
            <span className="mt-[3px] hidden text-[8px] font-semibold uppercase leading-none tracking-[0.2em] text-[#6C8294] sm:block">
              Property operations
            </span>
          </span>
        </Link>

        <nav aria-label="Primary" className="hidden items-center gap-[30px] lg:flex">
          {navItems.map((item) => (
            <HeaderLink key={item.id} href={item.href} label={item.label} active={isActive(item.id)} />
          ))}
        </nav>

        <div className="flex items-center gap-2">
          <Link to={PUBLIC_ROUTES.portalAccessSignIn} className={SIGN_IN}>
            Sign in
          </Link>
          <Link to={PUBLIC_ROUTES.portalAccessSignUp} className={`${REQUEST_ACCESS} max-[359px]:px-2.5 max-[359px]:text-xs`}>
            Request access
          </Link>
          <Sheet open={open} onOpenChange={setOpen}>
            <button type="button" className={`${MENU_BUTTON} lg:hidden`} aria-label="Open menu" onClick={() => setOpen(true)}>
              <Menu className="h-4 w-4" />
            </button>
            <SheetContent side="right" className="w-[min(100%,20rem)] border-[var(--public-line)] bg-[var(--public-white)] text-[var(--public-ink)]">
              <SheetHeader>
                <SheetTitle className="text-left font-heading text-[var(--public-navy)]">{config.brand.name}</SheetTitle>
                <SheetDescription className="text-left text-[var(--public-muted)]">Property operations access</SheetDescription>
              </SheetHeader>
              <nav aria-label="Mobile" className="mt-6 flex flex-col gap-1">
                {navItems.map((item) => (
                  <HeaderLink
                    key={item.id}
                    href={item.href}
                    label={item.label}
                    active={isActive(item.id)}
                    onClick={() => setOpen(false)}
                    className="self-start"
                  />
                ))}
                <div className="mt-4 flex flex-col gap-2 border-t border-[var(--public-line)] pt-4">
                  <Link to={PUBLIC_ROUTES.portalAccessSignUp} onClick={() => setOpen(false)} className={`${REQUEST_ACCESS} h-11 w-full justify-center rounded-[10px] px-4 text-sm`}>
                    Request access
                  </Link>
                  <Link to={PUBLIC_ROUTES.portalAccessSignIn} onClick={() => setOpen(false)} className={`inline-flex h-11 w-full items-center justify-center rounded-[10px] border border-[#CBD9E1] bg-[var(--public-white)] px-4 text-sm font-semibold text-[var(--public-ink)] ${FOCUS}`}>
                    Sign in
                  </Link>
                </div>
              </nav>
            </SheetContent>
          </Sheet>
        </div>
      </div>
    </header>
  );
}
