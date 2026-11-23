import { useEffect, useState } from "react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { supabase } from "@/integrations/supabase/client";
import { errorToast } from "@/shared/lib/errorToast";
import { Button } from "@/shared/components/ui/button";
import { Input } from "@/shared/components/ui/input";
import { Label } from "@/shared/components/ui/label";
import { Textarea } from "@/shared/components/ui/textarea";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle, DialogTrigger } from "@/shared/components/ui/dialog";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/shared/components/ui/select";
import { Loader2 } from "lucide-react";

interface OpenInvoice { id: string; invoice_number: string; balance_due: number; tenants: { name: string | null } | null }

/** Record money received outside the platform. It joins the approvals queue and only counts once the account owner accepts it. */
export function ManagerEvidenceDialog({ trigger }: { trigger: React.ReactNode }) {
  const queryClient = useQueryClient();
  const [open, setOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [invoiceId, setInvoiceId] = useState("");
  const [amount, setAmount] = useState("");
  const [date, setDate] = useState(() => new Date().toISOString().slice(0, 10));
  const [method, setMethod] = useState("bank");
  const [reference, setReference] = useState("");
  const [payer, setPayer] = useState("");
  const [proof, setProof] = useState("");
  const [notes, setNotes] = useState("");

  const invoices = useQuery({
    queryKey: ["open-invoices-for-evidence"],
    enabled: open,
    queryFn: async () => {
      const { data, error } = await (supabase as any)
        .from("invoices").select("id, invoice_number, balance_due, tenants(name)")
        .in("status", ["pending", "overdue", "partially_paid"]).gt("balance_due", 0)
        .order("due_date", { ascending: true }).limit(100);
      if (error) throw error;
      return (data ?? []) as OpenInvoice[];
    },
  });

  useEffect(() => { if (!open) { setInvoiceId(""); setAmount(""); setReference(""); setPayer(""); setProof(""); setNotes(""); } }, [open]);
  const picked = invoices.data?.find((i) => i.id === invoiceId);
  useEffect(() => { if (picked) setAmount(String(Number(picked.balance_due))); }, [picked?.id]); // eslint-disable-line react-hooks/exhaustive-deps

  const amt = Math.round((parseFloat(amount) || 0) * 100) / 100;
  const valid = !!invoiceId && amt > 0 && !!method && (reference.trim().length > 0 || proof.trim().length > 0);

  const submit = async () => {
    if (!valid) return;
    setBusy(true);
    try {
      const { error } = await (supabase as any).rpc("submit_manager_payment_evidence_atomic", {
        p_payload: { invoice_id: invoiceId, amount: amt, payment_date: date, payment_method: method, reference, payer_name: payer, proof_url: proof, notes },
      });
      if (error) throw error;
      toast.success("Sent for approval");
      void queryClient.invalidateQueries({ queryKey: ["agency-approvals-queue"] });
      void queryClient.invalidateQueries({ queryKey: ["manager-today-strip"] });
      setOpen(false);
    } catch (e) { errorToast("Couldn't submit the payment", e); } finally { setBusy(false); }
  };

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>{trigger}</DialogTrigger>
      <DialogContent className="max-w-lg">
        <DialogHeader>
          <DialogTitle>Record a payment received outside the platform</DialogTitle>
          <DialogDescription>Bank transfers, cash or cheques. The balance only changes after the account owner accepts it.</DialogDescription>
        </DialogHeader>
        <div className="space-y-3">
          <div className="space-y-1">
            <Label className="text-xs">Invoice</Label>
            <Select value={invoiceId} onValueChange={setInvoiceId}>
              <SelectTrigger><SelectValue placeholder={invoices.isLoading ? "Loading…" : "Choose an open invoice"} /></SelectTrigger>
              <SelectContent>
                {(invoices.data ?? []).map((i) => (
                  <SelectItem key={i.id} value={i.id}>{i.invoice_number} · {i.tenants?.name ?? "Tenant"} · {Number(i.balance_due).toLocaleString()}</SelectItem>
                ))}
              </SelectContent>
            </Select>
            {invoices.isError ? <p className="text-xs text-destructive">Couldn't load invoices.</p> : null}
          </div>
          <div className="grid grid-cols-2 gap-3">
            <div className="space-y-1"><Label className="text-xs">Amount</Label><Input inputMode="decimal" value={amount} onChange={(e) => setAmount(e.target.value)} /></div>
            <div className="space-y-1"><Label className="text-xs">Date received</Label><Input type="date" value={date} onChange={(e) => setDate(e.target.value)} /></div>
          </div>
          <div className="grid grid-cols-2 gap-3">
            <div className="space-y-1">
              <Label className="text-xs">Method</Label>
              <Select value={method} onValueChange={setMethod}>
                <SelectTrigger><SelectValue /></SelectTrigger>
                <SelectContent>
                  <SelectItem value="bank">Bank transfer</SelectItem><SelectItem value="cash">Cash</SelectItem>
                  <SelectItem value="cheque">Cheque</SelectItem><SelectItem value="mpesa">M-Pesa (outside platform)</SelectItem>
                </SelectContent>
              </Select>
            </div>
            <div className="space-y-1"><Label className="text-xs">Reference (or attach proof)</Label><Input value={reference} onChange={(e) => setReference(e.target.value)} /></div>
          </div>
          <div className="grid grid-cols-2 gap-3">
            <div className="space-y-1"><Label className="text-xs">Payer name</Label><Input value={payer} onChange={(e) => setPayer(e.target.value)} /></div>
            <div className="space-y-1"><Label className="text-xs">Proof link (optional)</Label><Input value={proof} onChange={(e) => setProof(e.target.value)} placeholder="https://…" /></div>
          </div>
          <div className="space-y-1"><Label className="text-xs">Notes</Label><Textarea rows={2} value={notes} onChange={(e) => setNotes(e.target.value)} maxLength={500} /></div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={() => setOpen(false)} disabled={busy}>Cancel</Button>
          <Button onClick={submit} disabled={!valid || busy}>{busy ? <Loader2 className="mr-2 h-4 w-4 animate-spin" /> : null}Send for approval</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
