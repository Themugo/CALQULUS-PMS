import { useEffect, useState } from "react";
import { useLocation } from "react-router-dom";

/**
 * Current URL hash, reacting to both router navigation and plain
 * anchor clicks (`hashchange`), which React Router does not observe.
 */
export function useLocationHash(): string {
  const { hash } = useLocation();
  const [windowHash, setWindowHash] = useState(() => (typeof window === "undefined" ? "" : window.location.hash));

  useEffect(() => {
    const sync = () => setWindowHash(window.location.hash);
    sync();
    window.addEventListener("hashchange", sync);
    return () => window.removeEventListener("hashchange", sync);
  }, [hash]);

  return hash || windowHash;
}
