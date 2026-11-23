import { Link } from "react-router-dom";
import { useAuth } from "@/features/auth/AuthContext";
import { useCurrency } from "@/shared/hooks/useCurrency";
import { useManagerTodayStrip } from "@/features/agency/lib/useAgencyMoney";
import { cn } from "@/shared/lib/utils";

/** One row that answers: what came in, what is late, what we hold for owners, what is waiting on me, what is empty. */
export function TodayStrip() {
  const { isSubmanager, submanagerPermissions } = useAuth();
  const allowed = !isSubmanager || (!!submanagerPermissions?.can_view_invoices && !submanagerPermissions?.restrict_to_assigned_properties);
  const { formatCurrency } = useCurrency();
  const { data, isLoading, isError } = useManagerTodayStrip(allowed);
  if (!allowed || isError) return null;

  const tiles = [
    { label: "Collected today", value: data ? formatCurrency(data.collected_today) : "", hint: data ? `${formatCurrency(data.collected_month)} this month` : "", href: "/payments" },
    { label: "Overdue now", value: data ? formatCurrency(data.overdue_amount) : "", hint: "Open invoices past due", href: "/billing?filter=overdue", warn: !!data && data.overdue_amount > 0 },
    { label: "Held for owners", value: data ? formatCurrency(data.held_for_owners) : "", hint: data ? `${formatCurrency(data.fee_earned)} fee earned` : "", href: "/payouts" },
    { label: "Waiting on you", value: data ? String(data.waiting_count) : "", hint: "Approvals, payouts, notices", href: "/approvals", warn: !!data && data.waiting_count > 0 },
    { label: "Vacant units", value: data ? String(data.vacant_units) : "", hint: "Ready to let", href: "/units" },
  ];

  return (
    <section aria-label="Today" className="grid grid-cols-2 gap-2 sm:grid-cols-3 lg:grid-cols-5">
      {tiles.map((t) => (
        <Link key={t.label} to={t.href} className={cn("min-h-11 rounded-xl border bg-card p-3 transition-colors hover:bg-muted/40", t.warn ? "border-warning/40" : "border-border")}>
          <p className="text-xs font-medium text-muted-foreground">{t.label}</p>
          {isLoading ? <div className="mt-2 h-6 w-20 animate-pulse rounded bg-muted" aria-busy="true" /> : <p className="mt-1 text-lg font-semibold tabular-nums">{t.value}</p>}
          <p className="mt-0.5 truncate text-[11px] text-muted-foreground">{t.hint}</p>
        </Link>
      ))}
    </section>
  );
}
