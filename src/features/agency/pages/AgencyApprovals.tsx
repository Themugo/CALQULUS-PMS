import { Link } from "react-router-dom";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { supabase } from "@/integrations/supabase/client";
import { useCurrency } from "@/shared/hooks/useCurrency";
import { Button } from "@/shared/components/ui/button";
import { ErrorState } from "@/shared/components/ui/error-state";
import { errorToast } from "@/shared/lib/errorToast";
import AgencyLayout from "@/features/agency/components/AgencyLayout";
import { ManagerEvidenceDialog } from "@/features/payments/components/ManagerEvidenceDialog";
import { Layout } from "@/shared/components/layout/Layout";
import { useAgencyApprovalsQueue } from "@/features/agency/lib/useAgencyMoney";
import { AGENCY_OPS_ROUTES, AGENCY_ROUTES, agencyPropertyPath } from "@/features/agency/lib/agencyPaths";

/** Everything waiting on a decision, in one place. Decisions use the same server functions as the pages that own them. */
export function ApprovalsView({ manager = false }: { manager?: boolean }) {
  const { formatCurrency } = useCurrency();
  const queryClient = useQueryClient();
  const { data, isLoading, isError, refetch } = useAgencyApprovalsQueue();
  const done = () => { void queryClient.invalidateQueries({ queryKey: ["agency-approvals-queue"] }); void queryClient.invalidateQueries({ queryKey: ["agency-payout-requests"] }); };

  const review = useMutation({
    mutationFn: async (v: { id: string; decision: "accepted" | "rejected" }) => {
      const { error } = await (supabase as any).rpc("review_agency_payment_evidence_atomic", {
        p_evidence_id: v.id, p_decision: v.decision,
        p_reason: v.decision === "accepted" ? "Accepted after Agency review." : "Rejected after Agency review.",
      });
      if (error) throw error;
    },
    onSuccess: () => { toast.success("Evidence updated"); done(); },
    onError: (e) => errorToast("Couldn't review the evidence", e),
  });
  const reviewManagerEvidence = useMutation({
    mutationFn: async (v: { id: string; decision: "accepted" | "rejected"; reason?: string }) => {
      const { error } = await (supabase as any).rpc("review_manager_payment_evidence_atomic", { p_evidence_id: v.id, p_decision: v.decision, p_reason: v.reason ?? null });
      if (error) throw error;
    },
    onSuccess: () => { toast.success("Payment evidence updated"); done(); void queryClient.invalidateQueries({ queryKey: ["manager-today-strip"] }); },
    onError: (e) => errorToast("Couldn't review the payment", e),
  });
  const decideAdjustment = useMutation({
    mutationFn: async (v: { id: string; decision: "approved" | "rejected"; note?: string }) => {
      const { error } = await (supabase as any).rpc("decide_invoice_adjustment_request_atomic", { p_request_id: v.id, p_decision: v.decision, p_note: v.note ?? null });
      if (error) throw error;
    },
    onSuccess: () => { toast.success("Request decided"); done(); void queryClient.invalidateQueries({ queryKey: ["manager-today-strip"] }); },
    onError: (e) => errorToast("Couldn't decide the request", e),
  });
  const askReason = (what: string) => {
    const r = window.prompt(`Reason for rejecting this ${what} (min 5 characters):`) ?? "";
    return r.trim().length >= 5 ? r.trim() : null;
  };
  const approvePayout = useMutation({
    mutationFn: async (id: string) => {
      const { error } = await supabase.rpc("transition_payout_request_atomic", { p_payout_id: id, p_target_status: "approved" } as never);
      if (error) throw error;
    },
    onSuccess: () => { toast.success("Payout approved"); done(); },
    onError: (e) => errorToast("Couldn't approve the payout", e),
  });

  const payoutsPath = manager ? "/payouts" : "/agency/payouts";
  const noticesPath = manager ? "/vacation-notices" : AGENCY_OPS_ROUTES.vacationNotices;
  const billingPath = manager ? "/billing" : AGENCY_ROUTES.billing;
  const propertyPath = (id: string) => (manager ? `/properties/${id}` : agencyPropertyPath(id));
  const total = (data?.evidence.length ?? 0) + (data?.manager_evidence?.length ?? 0) + (data?.adjustments?.length ?? 0) + (data?.payouts.length ?? 0) + (data?.notices.length ?? 0);
  const empty = <p className="py-3 text-sm text-muted-foreground">Nothing waiting.</p>;

  const shell = (children: React.ReactNode) =>
    manager ? (
      <Layout title="Approvals" subtitle="Outside payments, waivers and write-offs, owner payouts and move-out notices waiting for a decision.">{children}</Layout>
    ) : (
      <AgencyLayout title="Approvals" description="Payment evidence, waivers and write-offs, landlord payouts and move-out notices waiting for a decision.">{children}</AgencyLayout>
    );

  return shell(
    <>
      <div className="mx-auto w-full max-w-4xl space-y-6 px-4 py-4">
        {isError ? <ErrorState title="Couldn't load the approvals queue" onRetry={() => void refetch()} /> : null}
        {isLoading ? <div className="h-40 animate-pulse rounded-xl bg-muted" aria-busy="true" /> : null}
        {!isLoading && !isError && total === 0 ? <p className="rounded-xl border border-dashed border-border p-8 text-center text-sm text-muted-foreground">All caught up — nothing needs a decision.</p> : null}

        {!isLoading && !isError ? (<>
          {!manager ? (<section className="rounded-xl border border-border bg-card p-5">
            <h2 className="text-base font-semibold">Payment evidence <span className="text-muted-foreground">({data?.evidence.length ?? 0})</span></h2>
            {(data?.evidence.length ?? 0) === 0 ? empty : (
              <ul className="divide-y divide-border">{data!.evidence.map((e) => (
                <li key={e.id} className="flex flex-wrap items-center justify-between gap-2 py-3 text-sm">
                  <div><p className="font-medium">{formatCurrency(Number(e.amount))} · {e.payer ?? "Payer"}</p><p className="text-xs text-muted-foreground">{e.payment_date} · {e.status.replace("_", " ")}</p></div>
                  <div className="flex gap-2">
                    <Button size="sm" className="min-h-11" disabled={review.isPending} onClick={() => review.mutate({ id: e.id, decision: "accepted" })}>Accept</Button>
                    <Button size="sm" variant="outline" className="min-h-11" disabled={review.isPending} onClick={() => review.mutate({ id: e.id, decision: "rejected" })}>Reject</Button>
                    <Button size="sm" variant="ghost" className="min-h-11" asChild><Link to={billingPath}>Open</Link></Button>
                  </div>
                </li>))}</ul>)}
          </section>) : null}

          <section className="rounded-xl border border-border bg-card p-5">
            <div className="flex items-center justify-between gap-2">
              <h2 className="text-base font-semibold">Outside payments <span className="text-muted-foreground">({data?.manager_evidence?.length ?? 0})</span></h2>
              <ManagerEvidenceDialog trigger={<Button size="sm" variant="outline" className="min-h-11">Record a payment</Button>} />
            </div>
            {(data?.manager_evidence?.length ?? 0) === 0 ? empty : (
              <ul className="divide-y divide-border">{data!.manager_evidence.map((m) => (
                <li key={m.id} className="flex flex-wrap items-center justify-between gap-2 py-3 text-sm">
                  <div><p className="font-medium">{formatCurrency(Number(m.amount))} · {m.payer ?? "Payer"}</p><p className="text-xs text-muted-foreground">{m.payment_date} · {m.method}{m.reference ? ` · ${m.reference}` : ""}</p></div>
                  <div className="flex gap-2">
                    <Button size="sm" className="min-h-11" disabled={reviewManagerEvidence.isPending} onClick={() => reviewManagerEvidence.mutate({ id: m.id, decision: "accepted" })}>Accept</Button>
                    <Button size="sm" variant="outline" className="min-h-11" disabled={reviewManagerEvidence.isPending} onClick={() => { const r = askReason("payment"); if (r) reviewManagerEvidence.mutate({ id: m.id, decision: "rejected", reason: r }); }}>Reject</Button>
                  </div>
                </li>))}</ul>)}
          </section>

          <section className="rounded-xl border border-border bg-card p-5">
            <h2 className="text-base font-semibold">Waivers and write-offs <span className="text-muted-foreground">({data?.adjustments?.length ?? 0})</span></h2>
            {(data?.adjustments?.length ?? 0) === 0 ? empty : (
              <ul className="divide-y divide-border">{data!.adjustments.map((a) => (
                <li key={a.id} className="flex flex-wrap items-center justify-between gap-2 py-3 text-sm">
                  <div><p className="font-medium">{formatCurrency(Number(a.amount))} <span className="text-muted-foreground">· {a.type === "write_off" ? "Write-off" : a.type === "discount" ? "Discount" : "Penalty waiver"}{a.invoice_number ? ` · ${a.invoice_number}` : ""}</span></p><p className="text-xs text-muted-foreground">{a.reason}</p></div>
                  <div className="flex gap-2">
                    <Button size="sm" className="min-h-11" disabled={decideAdjustment.isPending} onClick={() => decideAdjustment.mutate({ id: a.id, decision: "approved" })}>Approve</Button>
                    <Button size="sm" variant="outline" className="min-h-11" disabled={decideAdjustment.isPending} onClick={() => { const r = askReason("request"); if (r) decideAdjustment.mutate({ id: a.id, decision: "rejected", note: r }); }}>Reject</Button>
                  </div>
                </li>))}</ul>)}
          </section>

          <section className="rounded-xl border border-border bg-card p-5">
            <h2 className="text-base font-semibold">{manager ? "Owner payouts" : "Landlord payouts"} <span className="text-muted-foreground">({data?.payouts.length ?? 0})</span></h2>
            {(data?.payouts.length ?? 0) === 0 ? empty : (
              <ul className="divide-y divide-border">{data!.payouts.map((p) => (
                <li key={p.id} className="flex flex-wrap items-center justify-between gap-2 py-3 text-sm">
                  <div><p className="font-medium">{formatCurrency(Number(p.amount))} <span className="capitalize text-muted-foreground">· {p.status}</span></p>
                    <Link to={propertyPath(p.property_id)} className="text-xs text-muted-foreground hover:underline">{p.period_start} to {p.period_end}</Link></div>
                  <div className="flex gap-2">
                    {p.status === "pending" ? <Button size="sm" className="min-h-11" disabled={approvePayout.isPending} onClick={() => approvePayout.mutate(p.id)}>Approve</Button> : null}
                    <Button size="sm" variant="outline" className="min-h-11" asChild><Link to={payoutsPath}>{p.status === "approved" ? "Record payment" : "Review"}</Link></Button>
                  </div>
                </li>))}</ul>)}
          </section>

          <section className="rounded-xl border border-border bg-card p-5">
            <h2 className="text-base font-semibold">Move-out notices <span className="text-muted-foreground">({data?.notices.length ?? 0})</span></h2>
            {(data?.notices.length ?? 0) === 0 ? empty : (
              <ul className="divide-y divide-border">{data!.notices.map((n) => (
                <li key={n.id} className="flex flex-wrap items-center justify-between gap-2 py-3 text-sm">
                  <div><p className="font-medium">{n.tenant ?? "Tenant"}{n.unit ? ` · ${n.unit}` : ""}</p><p className="text-xs text-muted-foreground">{n.property ?? "Building"}{n.move_out ? ` · leaving ${n.move_out}` : ""}</p></div>
                  <Button size="sm" variant="outline" className="min-h-11" asChild><Link to={noticesPath}>Open notice</Link></Button>
                </li>))}</ul>)}
          </section>
        </>) : null}
      </div>
    </>
  );
}

export default function AgencyApprovals() {
  return <ApprovalsView />;
}
