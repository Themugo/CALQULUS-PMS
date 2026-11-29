import React from "react";
import { Building2 } from "lucide-react";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/shared/components/ui/select";
import { usePropertyScope } from "@/features/properties/lib/PropertyScope";

const ALL = "__all__";

/** Header filter: whole portfolio or one property. Hidden when there is nothing to choose between. */
export const PropertyScopeSelect: React.FC = () => {
  const { options, propertyId, setPropertyId, loading } = usePropertyScope();
  if (loading || options.length < 2) return null;
  return (
    <div className="hidden md:flex items-center gap-1.5" data-testid="property-scope-select">
      <Building2 className="h-4 w-4 text-muted-foreground" aria-hidden="true" />
      <Select value={propertyId ?? ALL} onValueChange={(v) => setPropertyId(v === ALL ? null : v)}>
        <SelectTrigger className="h-9 w-[190px]" aria-label="Filter dashboard by property">
          <SelectValue />
        </SelectTrigger>
        <SelectContent>
          <SelectItem value={ALL}>All properties</SelectItem>
          {options.map((o) => (
            <SelectItem key={o.id} value={o.id}>{o.name}</SelectItem>
          ))}
        </SelectContent>
      </Select>
    </div>
  );
};

export default PropertyScopeSelect;
