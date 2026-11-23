import { useId, useState, type ReactNode } from "react";
import { ChevronDown } from "lucide-react";
import { cn } from "@/shared/lib/utils";

interface CollapsiblePanelsProps {
  title: string;
  description?: string;
  count?: number;
  children: ReactNode;
  defaultOpen?: boolean;
}

/**
 * Keeps deep-dive panels one click away without crowding the first screen.
 * Children mount only when opened, so their queries do not run until needed.
 */
export function CollapsiblePanels({ title, description, count, children, defaultOpen = false }: CollapsiblePanelsProps) {
  const [open, setOpen] = useState(defaultOpen);
  const id = useId();
  return (
    <section className="rounded-xl border border-border bg-card">
      <button
        type="button"
        aria-expanded={open}
        aria-controls={id}
        onClick={() => setOpen((v) => !v)}
        className="flex min-h-11 w-full items-center justify-between gap-3 px-4 py-3 text-left"
      >
        <span className="min-w-0">
          <span className="block text-sm font-semibold text-foreground">
            {title}
            {typeof count === "number" ? <span className="ml-2 text-xs font-normal text-muted-foreground">{count} panels</span> : null}
          </span>
          {description ? <span className="block text-xs text-muted-foreground">{description}</span> : null}
        </span>
        <ChevronDown className={cn("h-4 w-4 shrink-0 text-muted-foreground transition-transform", open && "rotate-180")} aria-hidden />
      </button>
      {open ? <div id={id} className="space-y-5 border-t border-border p-4">{children}</div> : null}
    </section>
  );
}
