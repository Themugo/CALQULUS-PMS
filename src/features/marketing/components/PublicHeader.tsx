import { useState } from "react";
import { Link, useLocation } from "react-router-dom";
import { Menu } from "lucide-react";
import { BrandMark } from "@/shared/components/branding/BrandMark";
import { Button } from "@/shared/components/ui/button";
import { Sheet, SheetContent, SheetHeader, SheetTitle, SheetDescription } from "@/shared/components/ui/sheet";
import { PUBLIC_ROUTES } from "@/features/marketing/publicConfig";
import { usePublicSiteConfig } from "@/features/marketing/hooks/usePublicSiteConfig";
import { DEFAULT_PUBLIC_SITE_CONFIG } from "@/features/marketing/publicSiteConfig";

const navClass = "inline-flex min-h-10 items-center rounded-lg px-3 py-2 font-heading text-sm font-semibold tracking-[-0.005em] text-slate-700 transition hover:bg-slate-100 hover:text-[var(--calqulus-navy-900)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary/60";

function HeaderLink({ href, label, onClick, active }: { href: string; label: string; onClick?: () => void; active?: boolean }) {
  if (href.startsWith("#")) return <a href={href} onClick={onClick} className={`${navClass} ${active ? "bg-primary/10 text-primary" : ""}`}>{label}</a>;
  if (/^(https?:\/\/|mailto:|tel:)/i.test(href)) return <a href={href} target={/^https?:\/\//i.test(href) ? "_blank" : undefined} rel={/^https?:\/\//i.test(href) ? "noreferrer" : undefined} onClick={onClick} className={`${navClass} ${active ? "bg-primary/10 text-primary" : ""}`}>{label}</a>;
  return <Link to={href} onClick={onClick} className={`${navClass} ${active ? "bg-primary/10 text-primary" : ""}`}>{label}</Link>;
}

export function PublicHeader() {
  const [open, setOpen] = useState(false);
  const { pathname } = useLocation();
  const { data } = usePublicSiteConfig();
  const config = data ?? DEFAULT_PUBLIC_SITE_CONFIG;
  const navItems = [
    { id: "home", label: "Overview", href: "/" },
    { id: "workspaces", label: "Workspaces", href: "/#portals" },
    { id: "pricing", label: "Plans", href: PUBLIC_ROUTES.pricing },
    { id: "support", label: "Support", href: "mailto:enterprise@calqulusrms.com" },
  ];
  return (
    <header className="sticky top-0 z-40 border-b border-[#D7E1EA] bg-white/95 pt-[env(safe-area-inset-top)] text-navy-deep shadow-[0_2px_12px_rgba(16,42,67,0.06)] backdrop-blur">
      <div className="mx-auto flex h-14 max-w-[1480px] items-center justify-between gap-3 px-3 sm:h-[62px] sm:px-4 lg:px-6">
        <Link to={PUBLIC_ROUTES.home} className="flex min-w-0 items-center rounded-lg focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-success" aria-label="CALQULUS home">
          <BrandMark size="nav" showWordmark lockup subtitleOverride="PROPERTY OPERATIONS" wordmarkOverride={config.brand.name} logoUrl={config.brand.logoUrl} fetchPriority="high" forcePlatform />
        </Link>
        <nav aria-label="Primary" className="hidden items-center gap-1 lg:flex">
          {navItems.map((item) => <HeaderLink key={item.id} href={item.href} label={item.label} active={item.href === pathname || item.href === `#${window.location.hash.slice(1)}`} />)}
        </nav>
        <div className="flex items-center gap-1.5">
          <Button asChild size="sm" variant="outline" className="hidden min-h-9 rounded-lg border-[#B9D2E1] px-3.5 font-heading text-sm font-semibold sm:inline-flex"><Link to={PUBLIC_ROUTES.portalAccessSignIn}>Sign in</Link></Button>
          <Button asChild size="sm" className="min-h-9 rounded-lg bg-[#00CBA8] px-3.5 font-heading text-sm font-bold text-[#06283A] hover:bg-[#20DDBB]"><Link to={PUBLIC_ROUTES.portalAccessSignUp}>Request access</Link></Button>
          <Sheet open={open} onOpenChange={setOpen}>
            <Button type="button" variant="outline" size="icon" className="border-border bg-white text-navy-deep hover:bg-muted lg:hidden" aria-label="Open menu" onClick={() => setOpen(true)}><Menu className="h-4 w-4"/></Button>
            <SheetContent side="right" className="w-[min(100%,20rem)] border-border bg-white text-navy-deep">
              <SheetHeader><SheetTitle className="text-left font-heading text-navy-deep">{config.brand.name}</SheetTitle><SheetDescription className="text-left text-muted-foreground">Property operations access</SheetDescription></SheetHeader>
              <nav aria-label="Mobile" className="mt-6 flex flex-col gap-1">{navItems.map((item) => <HeaderLink key={item.id} href={item.href} label={item.label} onClick={() => setOpen(false)} active={item.href === pathname || item.href === `#${window.location.hash.slice(1)}`} />)}<div className="mt-4 border-t border-border pt-4"><HeaderLink href="/#portals" label="Open workspaces" onClick={() => setOpen(false)}/><Button asChild className="mt-2 min-h-10 w-full bg-[#00CBA8] font-heading text-[#06283A] hover:bg-[#20DDBB]"><Link to={PUBLIC_ROUTES.portalAccessSignUp} onClick={() => setOpen(false)}>Request access</Link></Button><Button asChild variant="outline" className="mt-2 min-h-10 w-full font-heading"><Link to={PUBLIC_ROUTES.portalAccessSignIn} onClick={() => setOpen(false)}>Sign in</Link></Button></div></nav>
            </SheetContent>
          </Sheet>
        </div>
      </div>
      <span className="sr-only">Current path: {pathname}</span>
    </header>
  );
}
