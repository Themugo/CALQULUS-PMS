import React, { createContext, useCallback, useContext, useEffect, useMemo, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { supabase } from "@/integrations/supabase/client";
import { useAuth } from "@/features/auth/AuthContext";

export interface PropertyOption { id: string; name: string }

interface PropertyScopeValue {
  /** Selected property id, or null for the whole portfolio. Always one of `options`. */
  propertyId: string | null;
  propertyName: string | null;
  options: PropertyOption[];
  setPropertyId: (id: string | null) => void;
  loading: boolean;
}

const DEFAULT: PropertyScopeValue = { propertyId: null, propertyName: null, options: [], setPropertyId: () => {}, loading: false };
const PropertyScopeContext = createContext<PropertyScopeValue>(DEFAULT);

const EMPTY_OPTIONS: PropertyOption[] = [];
const storageKey = (userId: string) => `calqulus:propertyScope:${userId}`;

/**
 * Display filter only. The option list comes from `properties` through row-level security, so a user can
 * only ever pick a property they can already see; a stored or typed id that is not in that list is
 * discarded. Row-level security remains the access boundary for every query.
 */
export function resolveSelectedProperty(stored: string | null, options: PropertyOption[]): string | null {
  if (!stored) return null;
  return options.some((o) => o.id === stored) ? stored : null;
}

export const PropertyScopeProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const { user, userRole } = useAuth();
  const role = userRole?.role;
  const userId = user?.id;
  const enabled = !!userId && (role === "manager" || role === "submanager");
  const [stored, setStored] = useState<string | null>(null);

  useEffect(() => {
    if (!userId) { setStored(null); return; }
    try { setStored(localStorage.getItem(storageKey(userId))); } catch { setStored(null); }
  }, [userId]);

  const { data, isPending } = useQuery({
    queryKey: ["property-scope-options", userId],
    enabled,
    staleTime: 5 * 60 * 1000,
    queryFn: async (): Promise<PropertyOption[]> => {
      const { data, error } = await supabase.from("properties").select("id, name").order("name");
      if (error) throw error;
      return (data ?? []) as PropertyOption[];
    },
  });

  const options = data ?? EMPTY_OPTIONS;
  const propertyId = useMemo(() => resolveSelectedProperty(stored, options), [stored, options]);
  const setPropertyId = useCallback((id: string | null) => {
    setStored(id);
    if (!userId) return;
    try {
      if (id) localStorage.setItem(storageKey(userId), id); else localStorage.removeItem(storageKey(userId));
    } catch { /* storage unavailable: selection lasts for this session only */ }
  }, [userId]);

  const value = useMemo<PropertyScopeValue>(() => ({
    propertyId,
    propertyName: options.find((o) => o.id === propertyId)?.name ?? null,
    options: enabled ? options : [],
    setPropertyId,
    loading: enabled && isPending,
  }), [propertyId, options, enabled, setPropertyId, isPending]);

  return <PropertyScopeContext.Provider value={value}>{children}</PropertyScopeContext.Provider>;
};

export function usePropertyScope(): PropertyScopeValue {
  return useContext(PropertyScopeContext);
}
