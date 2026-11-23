import { Link } from "react-router-dom";
import { useCurrency } from "@/shared/hooks/useCurrency";
import { ErrorState } from "@/shared/components/ui/error-state";
import { useAgencyArrearsAgeing } from "@/features/agency/lib/useAgencyMoney";
import { AGENCY_ROUTES, agencyPropertyPath } from "@/features/agency/lib/agencyPaths";

const BUCKETS = [
  ["current", "Not yet due"], ["d1_30", "1–30 days"], ["d31_60", "31–60 days"], ["d61_90", "61–90 days"], ["d90_plus", "90+ days"],
] as const;

/** Arrears by age, plus the biggest debtors. Actions (remind, waive, discount, write off) live on Billing. */
export default function AgencyArrearsAgeing() {
  const { formatCurrency } = useCurrency();
  const { data, isLoading, isError, refetch } = useAgencyArrearsAgeing();
  if (isError) return <ErrorState title="Couldn't load arrears ageing" onRetry={() => void refetch()} />;
  const max = Math.max(1, ...BUCKETS.map(([k]) => Number(data?.[k] ?? 0)));
  return (
    <section aria-labelledby="agency-dashboard-ageing" className="rounded-xl border border-border bg-card p-5">
      <div className="mb-3 flex items-center justify-between gap-3">
        <h2 id="agency-dashboard-ageing" className="text-base font-semibold">Arrears ageing</h2>
        <Link to={AGENCY_ROUTES.billing} className="text-xs font-medium text-primary hover:underline">Open billing →</Link>
      </div>
      {isLoading ? <div className="h-32 animate-pulse rounded-lg bg-muted" aria-busy="true" /> : (
        <>
          <div className="space-y-2">
            {BUCKETS.map(([key, label]) => {
              const value = Number(data?.[key] ?? 0);
              return (
                <div key={key} className="flex items-center gap-3 text-xs">
                  <span className="w-24 shrink-0 text-muted-foreground">{label}</span>
                  <div className="h-2.5 flex-1 rounded-full bg-muted"><div className="h-full rounded-full bg-primary" style={{ width: `${(value / max) * 100}%` }} /></div>
                  <span className="w-28 shrink-0 text-right font-semibold tabular-nums">{formatCurrency(value)}</span>
                </div>
              );
            })}
          </div>
          <h3 className="mb-2 mt-5 text-xs font-semibold uppercase tracking-wide text-muted-foreground">Biggest debtors</h3>
          {(data?.top_debtors ?? []).length === 0 ? (
            <p className="text-sm text-muted-foreground">No overdue balances.</p>
          ) : (
            <ul className="divide-y divide-border">
              {data!.top_debtors.map((d) => (
                <li key={`${d.tenant_id}-${d.property_id}`} className="flex flex-wrap items-center justify-between gap-2 py-2 text-sm">
                  <div className="min-w-0">
                    <p className="truncate font-medium">{d.tenant_name ?? "Tenant"}{d.unit ? ` · ${d.unit}` : ""}</p>
                    <Link to={agencyPropertyPath(d.property_id)} className="text-xs text-muted-foreground hover:underline">{d.property_name ?? "Property"} · {d.oldest_days} days late</Link>
                  </div>
                  <span className="font-semibold tabular-nums text-destructive">{formatCurrency(d.overdue)}</span>
                </li>
              ))}
            </ul>
          )}
        </>
      )}
    </section>
  );
}
