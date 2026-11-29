import { useQuery } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { useAuth } from "@/features/auth/AuthContext";
import { resolveAgencyId } from "@/features/agency/lib/useAgencyOperationsConfig";

export interface AgencyPropertyMoney {
  property_id: string; property_name: string; destination: "manager" | "landlord";
  share_pct: number; collected: number; fee: number; deductions: number;
}
export interface AgencyClientMoney {
  landlord_user_id: string; landlord_name: string;
  collected_by_agency: number; collected_direct_by_landlord: number;
  agency_fee: number; deductions: number; payable_to_landlord: number; fee_due_from_landlord: number;
  paid_out: number; pending_payout: number; properties: AgencyPropertyMoney[];
}
export interface AgencyArrearsAgeing {
  current: number; d1_30: number; d31_60: number; d61_90: number; d90_plus: number; open_invoices: number;
  top_debtors: { tenant_id: string; tenant_name: string | null; unit: string | null; property_id: string; property_name: string | null; overdue: number; oldest_days: number }[];
}
export interface AgencyApprovalsQueue {
  evidence: { id: string; amount: number; payer: string | null; payment_date: string; status: string; property_id: string | null }[];
  manager_evidence: { id: string; amount: number; payer: string | null; method: string; reference: string | null; payment_date: string; property_id: string | null; invoice_id: string }[];
  adjustments: { id: string; type: "waive_penalty" | "discount" | "write_off"; amount: number; reason: string; invoice_id: string; property_id: string | null; invoice_number: string | null }[];
  payouts: { id: string; amount: number; status: string; property_id: string; landlord_user_id: string; period_start: string; period_end: string }[];
  notices: { id: string; tenant: string | null; unit: string | null; property: string | null; move_out: string | null }[];
}

export function useAgencyId() {
  const { user } = useAuth();
  return useQuery({
    queryKey: ["agency-id", user?.id],
    enabled: Boolean(user?.id),
    queryFn: () => resolveAgencyId(user?.id),
    staleTime: 5 * 60 * 1000,
  });
}

export function monthBounds(date = new Date()) {
  const y = date.getFullYear(), m = date.getMonth();
  const iso = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
  return { start: iso(new Date(y, m, 1)), end: iso(new Date(y, m + 1, 0)) };
}

export function useAgencyClientMoney(start: string, end: string, landlordId?: string | null) {
  // Agency users call the agency function; stand-alone managers (no agency) call the manager one.
  const { data: agencyId, isSuccess } = useAgencyId();
  return useQuery({
    queryKey: ["agency-client-money", agencyId ?? "manager", start, end, landlordId ?? null],
    enabled: isSuccess,
    queryFn: async () => {
      const { data, error } = agencyId
        ? await (supabase as any).rpc("get_agency_client_money", {
            p_agency_id: agencyId, p_period_start: start, p_period_end: end, p_landlord_id: landlordId ?? null,
          })
        : await (supabase as any).rpc("get_manager_client_money", {
            p_period_start: start, p_period_end: end, p_landlord_id: landlordId ?? null,
          });
      if (error) throw error;
      return (data?.clients ?? []) as AgencyClientMoney[];
    },
  });
}

export function useAgencyArrearsAgeing() {
  const { data: agencyId, isSuccess } = useAgencyId();
  return useQuery({
    queryKey: ["agency-arrears-ageing", agencyId ?? "manager"],
    enabled: isSuccess,
    queryFn: async () => {
      const { data, error } = agencyId
        ? await (supabase as any).rpc("get_agency_arrears_ageing", { p_agency_id: agencyId })
        : await (supabase as any).rpc("get_manager_arrears_ageing");
      if (error) throw error;
      return data as AgencyArrearsAgeing;
    },
  });
}

export function useAgencyApprovalsQueue() {
  const { data: agencyId, isSuccess } = useAgencyId();
  return useQuery({
    queryKey: ["agency-approvals-queue", agencyId ?? "manager"],
    enabled: isSuccess,
    queryFn: async () => {
      const { data, error } = agencyId
        ? await (supabase as any).rpc("get_agency_approvals_queue", { p_agency_id: agencyId })
        : await (supabase as any).rpc("get_manager_approvals_queue");
      if (error) throw error;
      // Normalise: a partial/older RPC payload must never crash the page.
      const q = (data ?? {}) as Partial<AgencyApprovalsQueue>;
      return {
        ...q,
        evidence: q.evidence ?? [],
        manager_evidence: q.manager_evidence ?? [],
        adjustments: q.adjustments ?? [],
        payouts: q.payouts ?? [],
        notices: q.notices ?? [],
      } as AgencyApprovalsQueue;
    },
  });
}

export interface ManagerTodayStrip {
  as_of: string; collected_today: number; collected_month: number; overdue_amount: number;
  held_for_owners: number; fee_earned: number; waiting_count: number; vacant_units: number;
}

/** Headline numbers for the Command center. Fails (and the strip hides) for staff who may not see portfolio money. */
export function useManagerTodayStrip(enabled = true) {
  return useQuery({
    queryKey: ["manager-today-strip"],
    enabled,
    retry: false,
    staleTime: 60 * 1000,
    queryFn: async () => {
      const { data, error } = await (supabase as any).rpc("get_manager_today_strip");
      if (error) throw error;
      return data as ManagerTodayStrip;
    },
  });
}
