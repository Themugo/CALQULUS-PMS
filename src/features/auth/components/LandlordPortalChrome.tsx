import type { ReactNode } from "react";
import { Wallet, Home, BarChart3 } from "lucide-react";
import { PROPERTY_IMAGES } from "@/features/marketing/propertyImages";
import { usePortalIdentity } from "@/core/product/PortalIdentityProvider";
import { PortalLoginLayout } from "@/features/auth/components/PortalLoginScreen";

/**
 * Landlord portal entry chrome — a clean, single-purpose sign-in screen
 * carrying the landlord portal's own identity (premium blue, property
 * imagery, "Landlord Portal" headline) via the shared PortalLoginLayout.
 */

export const LANDLORD_ACCENT = "#1769D2";

interface LandlordPortalShellProps {
  children: ReactNode;
}

export function LandlordPortalShell({ children }: LandlordPortalShellProps) {
  // This shell always represents the landlord portal, regardless of the
  // ambient path-derived identity — look it up explicitly rather than via
  // the (route-dependent) current-portal identity.
  const { identities } = usePortalIdentity();
  const identity = identities.landlord;
  return (
    <PortalLoginLayout
      portalId="landlord"
      accentHex={LANDLORD_ACCENT}
      backgroundImage={identity.backgroundImageUrl || PROPERTY_IMAGES.residential}
      badgeIcon={Wallet}
      portalName={identity.shortName}
      headlineLines={["Your property.", "Your returns.", "Clear visibility."]}
      slogan={identity.tagline}
      description="See how your properties are performing — occupancy, collections and your share, at a glance."
      features={[
        { icon: Home, label: "Portfolio", text: "Properties and occupancy." },
        { icon: Wallet, label: "Income", text: "Collections, balances and owner share." },
        { icon: BarChart3, label: "Statements", text: "Financial records and performance." },
      ]}
      trustLabel="Owner visibility · Financial clarity · Trusted management"
      layoutVariant="landlord"
    >
      {children}
    </PortalLoginLayout>
  );
}
