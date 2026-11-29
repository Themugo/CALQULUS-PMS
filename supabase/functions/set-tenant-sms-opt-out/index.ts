/**
 * set-tenant-sms-opt-out/index.ts
 *
 * Lets a manager (or an authorised sub-manager) read or record a tenant's SMS opt-out
 * on the tenant's behalf, using the EXISTING communication_opt_outs system
 * (record_comms_opt_out / clear_comms_opt_out / is_comms_opted_out, source "admin").
 * The send gate in _shared/sms.ts already honours these rows for reminder and
 * transactional SMS. The tenant is resolved by id and must belong to one of the caller's
 * effective managers; the phone number is never taken from the request.
 */
import { serve } from "std/http/server.ts";
import { withMiddleware, errorResponse } from "../_shared/middleware.ts";
import { tryFormatPhoneNumber } from "../_shared/sms.ts";
import { callerEffectiveManagerIds } from "../_shared/notifyAuthz.ts";
import { normaliseAddress } from "../_shared/commsPolicy.ts";

interface Req { tenantId: string; optOut?: boolean }

serve(
  withMiddleware(
    {
      functionName: "set-tenant-sms-opt-out",
      requireAuth: true,
      allowedRoles: ["manager", "agency", "submanager"],
      rateLimit: { maxPerHour: 60, failClosed: true },
    },
    async (req, ctx) => {
      const { tenantId, optOut }: Req = await req.json();
      if (typeof tenantId !== "string" || !/^[0-9a-f-]{36}$/i.test(tenantId)) {
        throw errorResponse("tenantId is required", 400);
      }
      if (optOut !== undefined && typeof optOut !== "boolean") {
        throw errorResponse("optOut must be a boolean", 400);
      }
      if (!ctx.user || ctx.user.id === "service-role") throw errorResponse("Forbidden", 403);

      const managerIds = await callerEffectiveManagerIds(ctx.supabase, ctx.user.id);
      const { data: tenant } = await ctx.supabase
        .from("tenants").select("id, phone, manager_id").eq("id", tenantId).maybeSingle();
      // Same response for "missing" and "not yours" so ids cannot be probed.
      if (!tenant || !managerIds.includes(tenant.manager_id)) throw errorResponse("Tenant not found", 404);

      const formatted = tenant.phone ? tryFormatPhoneNumber(tenant.phone) : null;
      const address = formatted ? normaliseAddress("sms", formatted) : null;
      if (!address) throw errorResponse("This tenant has no valid phone number", 422);

      if (optOut === true) {
        const { error } = await ctx.supabase.rpc("record_comms_opt_out", { p_channel: "sms", p_address: address, p_source: "admin" });
        if (error) throw errorResponse("Could not record opt-out", 500);
      } else if (optOut === false) {
        const { error } = await ctx.supabase.rpc("clear_comms_opt_out", { p_channel: "sms", p_address: address, p_source: "admin" });
        if (error) throw errorResponse("Could not clear opt-out", 500);
      }

      const { data: optedOut, error: readErr } = await ctx.supabase.rpc("is_comms_opted_out", { p_channel: "sms", p_address: address });
      if (readErr) throw errorResponse("Could not read opt-out status", 500);
      return { tenantId, optedOut: optedOut === true };
    },
  ),
);
