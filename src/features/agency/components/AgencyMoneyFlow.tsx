import { Link } from "react-router-dom";
import { useCurrency } from "@/shared/hooks/useCurrency";
import { useAgencyClientMoney, monthBounds } from "@/features/agency/lib/useAgencyMoney";
import { AGENCY_OPS_ROUTES } from "@/features/agency/lib/agencyPaths";

/** This month: collected, agency fees, held for landlords, paid out. Held money is never mixed with fee income. */
export default function AgencyMoneyFlow() {
  const { formatCurrency } = useCurrency();
  const { start, end } = monthBounds();
  const { data = [], isLoading } = useAgencyClientMoney(start, end);
  const sum = (pick: (c: (typeof data)[number]) => number) => data.reduce((s, c) => s + pick(c), 0);
  const collected = sum((c) => c.collected_by_agency);
  const fees = sum((c) => c.agency_fee);
  const payable = sum((c) => c.payable_to_landlord);
  const paid = sum((c) => c.paid_out);
  const pending = sum((c) => c.pending_payout);
  const held = Math.max(payable - paid - pending, 0);
  const tiles: [string, number][] = [
    ["Collected by agency", collected], ["Agency fees earned", fees], ["Owed to landlords", payable],
    ["Paid out", paid], ["Awaiting payout", pending + held],
  ];
  return (
    <section aria-labelledby="agency-dashboard-money" className="rounded-xl border border-border bg-card p-5">
      <div className="mb-3 flex items-center justify-between gap-3">
        <h2 id="agency-dashboard-money" className="text-base font-semibold">Money this month</h2>
        <Link to="/agency/payouts" className="text-xs font-medium text-primary hover:underline">Run payouts →</Link>
      </div>
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-5">
        {tiles.map(([label, value]) => (
          <div key={label} className="rounded-lg bg-muted/40 p-3">
            <p className="text-[11px] text-muted-foreground">{label}</p>
            <p className="mt-1 font-heading text-lg font-semibold tabular-nums">{isLoading ? "…" : formatCurrency(value)}</p>
          </div>
        ))}
      </div>
      <p className="mt-3 text-xs text-muted-foreground">Owed to landlords = collected by the agency − agency fee − deductions. Fees on rent landlords collect themselves are billed to them separately. See <Link to={AGENCY_OPS_ROUTES.statements} className="underline">statements</Link>.</p>
    </section>
  );
}
