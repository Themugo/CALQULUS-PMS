import type { ReactNode } from "react";
import { Home, Wallet, Wrench, FileText } from "lucide-react";
import { PROPERTY_IMAGES } from "@/features/marketing/propertyImages";
import { usePortalIdentity } from "@/core/product/PortalIdentityProvider";
import { PortalLoginLayout } from "@/features/auth/components/PortalLoginScreen";

/**
 * Tenant portal entry chrome — a compact, residential sign-in experience
 * with a distinct teal identity and a clear rental-record promise. Shared
 * authentication chrome remains unchanged for the other portals.
 */

export const TENANT_ACCENT = "#0D9488";

interface TenantPortalShellProps {
  children: ReactNode;
}

export function TenantPortalShell({ children }: TenantPortalShellProps) {
  // This shell always represents the tenant portal, regardless of the
  // ambient path-derived identity — look it up explicitly rather than via
  // the (route-dependent) current-portal identity.
  const { identities } = usePortalIdentity();
  const identity = identities.tenant;
  return (
    <PortalLoginLayout
      portalId="tenant"
      accentHex={TENANT_ACCENT}
      backgroundImage={identity.backgroundImageUrl || PROPERTY_IMAGES.residential}
      badgeIcon={Home}
      portalName={identity.shortName}
      headlineLines={["Your home.", "Your records.", "In one place."]}
      slogan={identity.tagline || "A clearer, more connected tenancy experience."}
      description="Rent, payments, documents and service requests — securely connected to your tenancy."
      features={[
        { icon: Wallet, label: "Payments", text: "Know what you paid, when you paid it and what remains due." },
        { icon: FileText, label: "Rental Record", text: "Keep contracts, receipts and property documents together." },
        { icon: Wrench, label: "Condition & Repairs", text: "Document maintenance and property condition with confidence." },
      ]}
      trustLabel="Secure tenant access · Clear rental records · Connected service"
      layoutVariant="tenant"
    >
      {children}
    </PortalLoginLayout>
  );
}
