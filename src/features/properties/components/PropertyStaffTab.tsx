import { useQuery } from "@tanstack/react-query";
import { Link } from "react-router-dom";
import { Users } from "lucide-react";
import { supabase } from "@/integrations/supabase/client";
import { Button } from "@/shared/components/ui/button";
import { Skeleton } from "@/shared/components/ui/skeleton";

interface PropertyStaffTabProps {
  propertyId: string;
  /** Where staff are created and assigned (manager Settings, agency controls). */
  manageHref: string;
}

interface StaffRow {
  userId: string;
  name: string;
  email: string;
}

/**
 * Staff assigned to ONE property. Assignment itself is edited in the team
 * screen so permissions stay in one place; this tab shows who can work here.
 */
export default function PropertyStaffTab({ propertyId, manageHref }: PropertyStaffTabProps) {
  const { data, isLoading, isError, refetch } = useQuery({
    queryKey: ["property-staff", propertyId],
    queryFn: async (): Promise<StaffRow[]> => {
      const { data: assignments, error } = await supabase
        .from("submanager_property_assignments")
        .select("submanager_user_id")
        .eq("property_id", propertyId);
      if (error) throw error;
      const ids = (assignments ?? []).map((row) => row.submanager_user_id);
      if (ids.length === 0) return [];
      const { data: profiles, error: profileError } = await supabase
        .from("profiles")
        .select("id, email, full_name")
        .in("id", ids);
      if (profileError) throw profileError;
      return ids.map((id) => {
        const profile = (profiles ?? []).find((p) => p.id === id);
        return { userId: id, name: profile?.full_name ?? profile?.email ?? "Staff member", email: profile?.email ?? "" };
      });
    },
  });

  return (
    <section className="rounded-xl border border-border bg-card p-5">
      <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 className="flex items-center gap-2 text-sm font-semibold">
            <Users className="h-4 w-4 text-primary" aria-hidden /> Staff on this property
          </h3>
          <p className="mt-1 text-xs text-muted-foreground">
            People who can work on this property. Change who is assigned, and what they may do, in the team screen.
          </p>
        </div>
        <Button variant="outline" size="sm" className="min-h-11" asChild>
          <Link to={manageHref}>Manage staff</Link>
        </Button>
      </div>
      {isLoading ? (
        <Skeleton className="h-16 w-full" />
      ) : isError ? (
        <p className="text-sm text-muted-foreground">
          Couldn't load staff.{" "}
          <button type="button" className="font-medium text-primary underline" onClick={() => void refetch()}>
            Try again
          </button>
        </p>
      ) : (data ?? []).length === 0 ? (
        <p className="py-4 text-sm text-muted-foreground">No staff assigned to this property yet.</p>
      ) : (
        <ul className="divide-y divide-border rounded-lg border border-border">
          {(data ?? []).map((row) => (
            <li key={row.userId} className="px-4 py-3">
              <p className="text-sm font-medium">{row.name}</p>
              {row.email ? <p className="text-xs text-muted-foreground">{row.email}</p> : null}
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
