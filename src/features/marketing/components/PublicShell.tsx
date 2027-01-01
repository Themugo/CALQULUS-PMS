import { useEffect, useRef, type ReactNode } from "react";
import { useLocation } from "react-router-dom";
import { PublicFooter } from "@/features/marketing/components/PublicFooter";
import { MobileTabBar } from "@/features/marketing/components/MobileAppChrome";
import { PublicHeader } from "@/features/marketing/components/PublicHeader";

interface PublicShellProps {
  children: ReactNode;
}

/** Scroll to in-page anchors after router navigation (pushState does not scroll natively). */
function useHashScroll() {
  const { pathname, hash } = useLocation();
  const previous = useRef({ pathname, hash });

  useEffect(() => {
    const changedPath = previous.current.pathname !== pathname;
    const clearedHash = Boolean(previous.current.hash) && !hash;
    previous.current = { pathname, hash };

    if (hash) {
      const target = document.getElementById(decodeURIComponent(hash.slice(1)));
      if (typeof target?.scrollIntoView === "function") target.scrollIntoView({ block: "start" });
      return;
    }

    // pushState keeps the old scroll offset: return to the top for a new page
    // or when an in-page anchor (e.g. /#portals → /) is cleared.
    if (changedPath || clearedHash) window.scrollTo({ top: 0 });
  }, [pathname, hash]);
}

export function PublicShell({ children }: PublicShellProps) {
  useHashScroll();
  return (
    <div className="public-canvas min-h-screen antialiased text-foreground pb-[calc(4rem+env(safe-area-inset-bottom))] lg:pb-0">
      <a
        href="#main-content"
        className="sr-only focus:not-sr-only focus:absolute focus:left-4 focus:top-4 focus:z-50 focus:rounded-md focus:bg-card focus:px-4 focus:py-2 focus:text-sm focus:shadow-md"
      >
        Skip to content
      </a>
      <PublicHeader />
      <main id="main-content" tabIndex={-1} className="outline-none">{children}</main>
      <PublicFooter />
      <MobileTabBar />
    </div>
  );
}
