import { useMemo, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Banknote } from "lucide-react";
import { toast } from "sonner";
import { supabase } from "@/integrations/supabase/client";
import { useAuth } from "@/features/auth/AuthContext";
import { useCurrency } from "@/shared/hooks/useCurrency";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { Badge } from "@/shared/components/ui/badge";
import { ErrorState } from "@/shared/components/ui/error-state";
import AgencyLayout from "@/features/agency/components/AgencyLayout";
import { Layout } from "@/shared/components/layout/Layout";
import { monthBounds, useAgencyClientMoney } from "@/features/agency/lib/useAgencyMoney";
import { errorToast } from "@/shared/lib/errorToast";

interface PayoutRow {
  id: string; property_id: string; landlord_user_id: string; amount: number; status: string;
  period_start: string; period_end: string; payment_reference: string | null; created_at: string;
}

const METHODS = [["bank", "Bank transfer"], ["mpesa", "M-Pesa"], ["cheque", "Cheque"], ["cash", "Cash"]] as const;

export function PayoutsView({ manager = false }: { manager?: boolean }) {
  const { user } = useAuth();
  const { formatCurrency } = useCurrency();
  const shell = (children: React.ReactNode) =>
    manager ? (
      <Layout title="Owner payouts" subtitle="Pay each owner what is owed after your fee and deductions. Request, approve, then record the payment reference.">{children}</Layout>
    ) : (
      <AgencyLayout title="Payouts" description="Pay each landlord what is owed after the agency fee and deductions. Request, approve, then record the payment reference.">{children}</AgencyLayout>
    );
  const queryClient = useQueryClient();
  const [month, setMonth] = useState(() => monthBounds().start.slice(0, 7));
  const { start, end } = useMemo(() => {
    const [y, m] = month.split("-").map(Number);
    return monthBounds(new Date(y, (m || 1) - 1, 1));
  }, [month]);
  const money = useAgencyClientMoney(start, end);
  const [amounts, setAmounts] = useState<Record<string, string>>({});
  const [paying, setPaying] = useState<string | null>(null);
  const [reference, setReference] = useState("");
  const [method, setMethod] = useState<string>("bank");
  const [rejecting, setRejecting] = useState<string | null>(null);
  const [reason, setReason] = useState("");

  const requests = useQuery({
    queryKey: ["agency-payout-requests", user?.id],
    enabled: Boolean(user?.id),
    queryFn: async () => {
      const { data, error } = await supabase
        .from("payout_requests")
        .select("id, property_id, landlord_user_id, amount, status, period_start, period_end, payment_reference, created_at")
        .eq("manager_id", user!.id)
        .order("created_at", { ascending: false })
        .limit(60);
      if (error) throw error;
      return (data ?? []) as PayoutRow[];
    },
  });

  const names = useMemo(() => {
    const map = new Map<string, string>();
    for (const c of money.data ?? []) {
      map.set(c.landlord_user_id, c.landlord_name);
      for (const p of c.properties) map.set(p.property_id, p.property_name);
    }
    return map;
  }, [money.data]);

  const refresh = () => {
    void queryClient.invalidateQueries({ queryKey: ["agency-client-money"] });
    void queryClient.invalidateQueries({ queryKey: ["agency-payout-requests"] });
    void queryClient.invalidateQueries({ queryKey: ["agency-approvals-queue"] });
  };

  const create = useMutation({
    mutationFn: async (v: { propertyId: string; landlordId: string; amount: number }) => {
      const { error } = await supabase.rpc("create_payout_request_atomic", {
        p_property_id: v.propertyId, p_landlord_user_id: v.landlordId, p_amount: v.amount,
        p_period_start: start, p_period_end: end, p_notes: "Agency payout run",
      });
      if (error) throw error;
    },
    onSuccess: () => { toast.success("Payout requested"); refresh(); },
    onError: (e) => errorToast("Couldn't create the payout", e),
  });

  const transition = useMutation({
    mutationFn: async (v: { id: string; status: "approved" | "paid" | "rejected" }) => {
      const { error } = await supabase.rpc("transition_payout_request_atomic", {
        p_payout_id: v.id, p_target_status: v.status,
        p_payment_method: v.status === "paid" ? method : null,
        p_payment_reference: v.status === "paid" ? reference.trim() : null,
        p_rejection_reason: v.status === "rejected" ? reason.trim() || "Rejected by agency" : null,
      } as never);
      if (error) throw error;
    },
    onSuccess: (_d, v) => {
      toast.success(v.status === "paid" ? "Marked as paid" : v.status === "approved" ? "Payout approved" : "Payout rejected");
      setPaying(null); setRejecting(null); setReference(""); setReason(""); refresh();
    },
    onError: (e) => errorToast("Couldn't update the payout", e),
  });

  return shell(
    <>
      <div className="mx-auto w-full max-w-6xl space-y-6 px-4 py-4">
        <div className="flex flex-wrap items-end gap-3">
          <label className="text-sm font-medium">
            Period
            <Input type="month" value={month} onChange={(e) => setMonth(e.target.value)} className="mt-1 min-h-11 w-44" />
          </label>
          <p className="pb-2 text-xs text-muted-foreground">Only rent the agency collected is paid out here. Rent landlords collect directly is shown for reference.</p>
        </div>

        {money.isError ? <ErrorState title="Couldn't load client money" onRetry={() => void money.refetch()} /> : null}
        {money.isLoading ? <div className="h-40 animate-pulse rounded-xl bg-muted" aria-busy="true" /> : null}
        {!money.isLoading && !money.isError && (money.data ?? []).length === 0 ? (
          <p className="rounded-xl border border-dashed border-border p-8 text-center text-sm text-muted-foreground">No landlord clients with buildings yet.</p>
        ) : null}

        {(money.data ?? []).map((c) => {
          const held = Math.max(c.payable_to_landlord - c.paid_out - c.pending_payout, 0);
          return (
            <section key={c.landlord_user_id} className="rounded-xl border border-border bg-card p-5">
              <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
                <h2 className="flex items-center gap-2 text-base font-semibold"><Banknote className="h-4 w-4 text-primary" aria-hidden />{c.landlord_name}</h2>
                <Badge variant="outline">Still to pay: {formatCurrency(held)}</Badge>
              </div>
              <dl className="grid grid-cols-2 gap-2 text-xs sm:grid-cols-4 lg:grid-cols-7">
                {([
                  ["Collected by agency", c.collected_by_agency], ["Collected by landlord", c.collected_direct_by_landlord],
                  ["Agency fee", c.agency_fee], ["Deductions", c.deductions], ["Owed to landlord", c.payable_to_landlord],
                  ["Paid out", c.paid_out], ["Pending payout", c.pending_payout],
                ] as [string, number][]).map(([label, value]) => (
                  <div key={label} className="rounded-lg bg-muted/40 p-2.5"><dt className="text-muted-foreground">{label}</dt><dd className="mt-0.5 text-sm font-semibold tabular-nums">{formatCurrency(value)}</dd></div>
                ))}
              </dl>
              <div className="mt-4 overflow-x-auto">
                <table className="w-full min-w-[560px] text-sm">
                  <thead><tr className="text-left text-xs text-muted-foreground"><th className="py-2 pr-3">Building</th><th className="pr-3">Collected</th><th className="pr-3">Fee</th><th className="pr-3">Deductions</th><th className="pr-3">Net</th><th className="text-right">Payout</th></tr></thead>
                  <tbody className="divide-y divide-border">
                    {c.properties.map((p) => {
                      const net = Math.max(p.collected - p.fee - p.deductions, 0);
                      const key = `${c.landlord_user_id}:${p.property_id}`;
                      const agencyHeld = p.destination === "manager";
                      return (
                        <tr key={key}>
                          <td className="py-2 pr-3 font-medium">{p.property_name}{!agencyHeld ? <span className="ml-2 text-xs text-muted-foreground">landlord collects</span> : null}</td>
                          <td className="pr-3 tabular-nums">{formatCurrency(p.collected)}</td>
                          <td className="pr-3 tabular-nums">{formatCurrency(p.fee)}</td>
                          <td className="pr-3 tabular-nums">{formatCurrency(p.deductions)}</td>
                          <td className="pr-3 font-semibold tabular-nums">{formatCurrency(net)}</td>
                          <td className="py-2 text-right">
                            {agencyHeld ? (
                              <span className="inline-flex items-center gap-2">
                                <Input aria-label={`Payout amount for ${p.property_name}`} inputMode="decimal" className="h-9 w-28 text-right" placeholder={net.toFixed(2)}
                                  value={amounts[key] ?? ""} onChange={(e) => setAmounts((a) => ({ ...a, [key]: e.target.value }))} />
                                <Button size="sm" className="min-h-11" disabled={create.isPending || net <= 0}
                                  onClick={() => {
                                    const amount = Number(amounts[key] || net);
                                    if (!(amount > 0)) return toast.error("Enter an amount above zero");
                                    create.mutate({ propertyId: p.property_id, landlordId: c.landlord_user_id, amount });
                                  }}>Request</Button>
                              </span>
                            ) : <span className="text-xs text-muted-foreground">—</span>}
                          </td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            </section>
          );
        })}

        <section className="rounded-xl border border-border bg-card p-5">
          <h2 className="mb-3 text-base font-semibold">Payout requests</h2>
          {requests.isError ? <ErrorState title="Couldn't load payout requests" onRetry={() => void requests.refetch()} /> : null}
          {(requests.data ?? []).length === 0 && !requests.isLoading ? <p className="text-sm text-muted-foreground">No payout requests yet.</p> : null}
          <ul className="divide-y divide-border">
            {(requests.data ?? []).map((r) => (
              <li key={r.id} className="py-3">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="min-w-0 text-sm">
                    <p className="font-medium">{names.get(r.landlord_user_id) ?? "Landlord"} · {names.get(r.property_id) ?? "Building"}</p>
                    <p className="text-xs text-muted-foreground">{r.period_start} to {r.period_end}{r.payment_reference ? ` · ref ${r.payment_reference}` : ""}</p>
                  </div>
                  <div className="flex items-center gap-2">
                    <span className="font-semibold tabular-nums">{formatCurrency(Number(r.amount))}</span>
                    <Badge variant="outline" className="capitalize">{r.status}</Badge>
                    {r.status === "pending" ? (<>
                      <Button size="sm" className="min-h-11" disabled={transition.isPending} onClick={() => transition.mutate({ id: r.id, status: "approved" })}>Approve</Button>
                      <Button size="sm" variant="outline" className="min-h-11" onClick={() => { setRejecting(rejecting === r.id ? null : r.id); setPaying(null); }}>Reject</Button>
                    </>) : null}
                    {r.status === "approved" ? <Button size="sm" className="min-h-11" onClick={() => { setPaying(paying === r.id ? null : r.id); setRejecting(null); }}>Mark paid</Button> : null}
                  </div>
                </div>
                {paying === r.id ? (
                  <form className="mt-3 flex flex-wrap items-end gap-2" onSubmit={(e) => { e.preventDefault(); if (!reference.trim()) return toast.error("Enter the payment reference"); transition.mutate({ id: r.id, status: "paid" }); }}>
                    <label className="text-xs font-medium">Method
                      <select value={method} onChange={(e) => setMethod(e.target.value)} className="mt-1 block h-11 rounded-md border border-input bg-background px-2 text-sm">
                        {METHODS.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
                      </select></label>
                    <label className="text-xs font-medium">Payment reference
                      <Input value={reference} onChange={(e) => setReference(e.target.value)} className="mt-1 min-h-11 w-56" /></label>
                    <Button type="submit" className="min-h-11" disabled={transition.isPending}>Confirm paid</Button>
                    <Button type="button" variant="outline" className="min-h-11" onClick={() => setPaying(null)}>Cancel</Button>
                  </form>
                ) : null}
                {rejecting === r.id ? (
                  <form className="mt-3 flex flex-wrap items-end gap-2" onSubmit={(e) => { e.preventDefault(); transition.mutate({ id: r.id, status: "rejected" }); }}>
                    <label className="text-xs font-medium">Reason
                      <Input value={reason} onChange={(e) => setReason(e.target.value)} className="mt-1 min-h-11 w-72" /></label>
                    <Button type="submit" variant="destructive" className="min-h-11" disabled={transition.isPending}>Confirm reject</Button>
                    <Button type="button" variant="outline" className="min-h-11" onClick={() => setRejecting(null)}>Cancel</Button>
                  </form>
                ) : null}
              </li>
            ))}
          </ul>
        </section>
      </div>
    </>
  );
}

export default function AgencyPayouts() {
  return <PayoutsView />;
}
