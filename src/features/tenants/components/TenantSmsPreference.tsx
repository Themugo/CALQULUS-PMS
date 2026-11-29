import React from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { Switch } from "@/shared/components/ui/switch";
import { Label } from "@/shared/components/ui/label";
import { useToast } from "@/shared/hooks/use-toast";

interface Props {
  tenantId: string;
  hasPhone: boolean;
}

async function callOptOut(tenantId: string, optOut?: boolean): Promise<boolean> {
  const { data, error } = await supabase.functions.invoke("set-tenant-sms-opt-out", {
    body: optOut === undefined ? { tenantId } : { tenantId, optOut },
  });
  if (error) throw error;
  return (data as { optedOut?: boolean } | null)?.optedOut === true;
}

/** Shows and records whether the tenant has opted out of non-essential SMS (reminders and notices). */
export const TenantSmsPreference: React.FC<Props> = ({ tenantId, hasPhone }) => {
  const { toast } = useToast();
  const qc = useQueryClient();
  const key = ["tenant-sms-opt-out", tenantId];
  const { data: optedOut, isLoading, isError } = useQuery({
    queryKey: key,
    enabled: hasPhone,
    queryFn: () => callOptOut(tenantId),
  });
  const mutate = useMutation({
    mutationFn: (next: boolean) => callOptOut(tenantId, next),
    onSuccess: (value) => {
      qc.setQueryData(key, value);
      toast({ title: value ? "SMS reminders turned off for this tenant" : "SMS reminders turned on for this tenant" });
    },
    onError: () => toast({ title: "Could not update SMS preference", variant: "destructive" }),
  });

  if (!hasPhone) {
    return <p className="text-xs text-muted-foreground">Add a phone number to manage SMS reminders.</p>;
  }
  return (
    <div className="flex items-center justify-between gap-3 rounded-md border border-border p-3" data-testid="tenant-sms-preference">
      <div>
        <Label htmlFor={`sms-pref-${tenantId}`} className="text-sm font-medium">SMS reminders and notices</Label>
        <p className="text-xs text-muted-foreground">
          {isError
            ? "Preference could not be loaded."
            : "Off means this tenant is skipped for reminders and notices. Receipts and security messages still go out by their own rules."}
        </p>
      </div>
      <Switch
        id={`sms-pref-${tenantId}`}
        checked={optedOut === false}
        disabled={isLoading || isError || mutate.isPending}
        onCheckedChange={(on) => mutate.mutate(!on)}
        aria-label="Send SMS reminders and notices to this tenant"
      />
    </div>
  );
};

export default TenantSmsPreference;
