import { useMemo, useState } from "react";
import { Download, Printer } from "lucide-react";
import { useCurrency } from "@/shared/hooks/useCurrency";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { ErrorState } from "@/shared/components/ui/error-state";
import { monthBounds, useAgencyClientMoney } from "@/features/agency/lib/useAgencyMoney";

/** One statement per landlord across every building they own with this agency. */
export default function AgencyLandlordStatementPack({ manager = false }: { manager?: boolean }) {
  const feeLabel = manager ? "Management fee" : "Agency fee";
  const collectorLabel = manager ? "You" : "Agency";
  const ownerLabel = manager ? "Owner" : "Landlord";
  const { formatCurrency } = useCurrency();
  const [month, setMonth] = useState(() => monthBounds().start.slice(0, 7));
  const [landlord, setLandlord] = useState("");
  const { start, end } = useMemo(() => { const [y, m] = month.split("-").map(Number); return monthBounds(new Date(y, (m || 1) - 1, 1)); }, [month]);
  const { data = [], isLoading, isError, refetch } = useAgencyClientMoney(start, end);
  const clients = landlord ? data.filter((c) => c.landlord_user_id === landlord) : data;

  const downloadCsv = () => {
    const esc = (v: string | number) => `"${String(v).replace(/"/g, '""')}"`;
    const rows = [[ownerLabel, "Building", "Collected", feeLabel, "Deductions", "Net", "Collected by"]];
    for (const c of clients) for (const p of c.properties) {
      rows.push([c.landlord_name, p.property_name, p.collected.toFixed(2), p.fee.toFixed(2), p.deductions.toFixed(2), Math.max(p.collected - p.fee - p.deductions, 0).toFixed(2), p.destination === "manager" ? collectorLabel : ownerLabel]);
    }
    const blob = new Blob([rows.map((r) => r.map(esc).join(",")).join("\n")], { type: "text/csv" });
    const a = document.createElement("a"); a.href = URL.createObjectURL(blob); a.download = `${manager ? "owner" : "landlord"}-statements-${month}.csv`; a.click(); URL.revokeObjectURL(a.href);
  };

  return (
    <section aria-labelledby="landlord-pack" className="mx-auto mb-6 w-full max-w-6xl rounded-xl border border-border bg-card p-5 print:border-0">
      <div className="mb-4 flex flex-wrap items-end justify-between gap-3">
        <div>
          <h2 id="landlord-pack" className="text-base font-semibold">{ownerLabel} statement pack</h2>
          <p className="text-xs text-muted-foreground">{manager ? "One statement per owner across all their buildings, with your management fee and deductions taken off." : "One statement per landlord across all their buildings, with the agency fee and deductions taken off."}</p>
        </div>
        <div className="flex flex-wrap items-end gap-2 print:hidden">
          <label className="text-xs font-medium">Month<Input type="month" value={month} onChange={(e) => setMonth(e.target.value)} className="mt-1 min-h-11 w-40" /></label>
          <label className="text-xs font-medium">{ownerLabel}
            <select value={landlord} onChange={(e) => setLandlord(e.target.value)} className="mt-1 block h-11 rounded-md border border-input bg-background px-2 text-sm">
              <option value="">{manager ? "All owners" : "All landlords"}</option>
              {data.map((c) => <option key={c.landlord_user_id} value={c.landlord_user_id}>{c.landlord_name}</option>)}
            </select></label>
          <Button variant="outline" className="min-h-11" onClick={downloadCsv} disabled={clients.length === 0}><Download className="mr-2 h-4 w-4" aria-hidden />CSV</Button>
          <Button variant="outline" className="min-h-11" onClick={() => window.print()} disabled={clients.length === 0}><Printer className="mr-2 h-4 w-4" aria-hidden />Print</Button>
        </div>
      </div>
      {isError ? <ErrorState title="Couldn't load statements" onRetry={() => void refetch()} /> : null}
      {isLoading ? <div className="h-24 animate-pulse rounded-lg bg-muted" aria-busy="true" /> : null}
      {!isLoading && !isError && clients.length === 0 ? <p className="py-4 text-sm text-muted-foreground">{manager ? "No owners linked to your properties yet." : "No landlord clients to show."}</p> : null}
      <div className="space-y-5">
        {clients.map((c) => (
          <div key={c.landlord_user_id} className="rounded-lg border border-border p-4 break-inside-avoid">
            <div className="flex flex-wrap items-baseline justify-between gap-2"><h3 className="font-semibold">{c.landlord_name}</h3><span className="text-xs text-muted-foreground">{start} to {end}</span></div>
            <div className="mt-2 overflow-x-auto"><table className="w-full min-w-[520px] text-sm">
              <thead><tr className="text-left text-xs text-muted-foreground"><th className="py-1.5 pr-3">Building</th><th className="pr-3 text-right">Collected</th><th className="pr-3 text-right">{feeLabel}</th><th className="pr-3 text-right">Deductions</th><th className="text-right">Net</th></tr></thead>
              <tbody className="divide-y divide-border">{c.properties.map((p) => (
                <tr key={p.property_id}><td className="py-1.5 pr-3">{p.property_name}{p.destination === "landlord" ? <span className="ml-2 text-xs text-muted-foreground">landlord collects</span> : null}</td>
                  <td className="pr-3 text-right tabular-nums">{formatCurrency(p.collected)}</td><td className="pr-3 text-right tabular-nums">{formatCurrency(p.fee)}</td><td className="pr-3 text-right tabular-nums">{formatCurrency(p.deductions)}</td>
                  <td className="text-right font-medium tabular-nums">{formatCurrency(Math.max(p.collected - p.fee - p.deductions, 0))}</td></tr>))}</tbody>
              <tfoot><tr className="border-t border-border font-semibold"><td className="py-2 pr-3">{manager ? "Total owed to owner" : "Total owed to landlord"}</td><td colSpan={3} /><td className="text-right tabular-nums">{formatCurrency(c.payable_to_landlord)}</td></tr>
                <tr className="text-xs text-muted-foreground"><td className="pr-3">Already paid out · pending</td><td colSpan={3} /><td className="text-right tabular-nums">{formatCurrency(c.paid_out)} · {formatCurrency(c.pending_payout)}</td></tr></tfoot>
            </table></div>
          </div>
        ))}
      </div>
    </section>
  );
}
