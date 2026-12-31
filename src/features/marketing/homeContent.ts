/** Approved public homepage copy — single source of truth for the marketing home. */

export const PUBLIC_WRAP = "mx-auto w-full max-w-[1216px] px-5 sm:px-7 lg:px-8";

export const PUBLIC_EYEBROW = "flex items-center gap-2.5 text-xs font-semibold uppercase tracking-[0.16em]";

export const HOME_HERO = {
  eyebrow: "Property operations & financial management",
  titleLead: ["Every property.", "Every operation."],
  titleAccent: "One connected system.",
  lede: "Manage estates, apartments, commercial and mixed-use portfolios — properties, tenants, leases, rent collection, maintenance and owner payouts — in one secure platform.",
  primaryCta: "Access your workspace",
  secondaryCta: "Request access",
  caption: "Illustrative product view — sample data",
} as const;

export const WORKSPACE_SECTION = {
  eyebrow: "Workspace portals",
  title: "One platform. Four dedicated workspaces.",
  note: "Choose your role to go straight to its secure sign-in.",
  cardCta: "Sign in to workspace",
  invitationNote: "Agency and landlord accounts are created by invitation from a property manager or from CALQULUS.",
} as const;

export const CORE_OPERATIONS_SECTION = {
  eyebrow: "Core operations",
  title: "Everything behind a well-managed property.",
  lede: "Six connected work areas inside every workspace.",
} as const;

export const CORE_OPERATIONS = [
  { id: "properties", title: "Properties & units", detail: "Property and unit register", icon: "building" },
  { id: "tenants", title: "Tenants & leases", detail: "Occupancy, agreements and renewals", icon: "users" },
  { id: "billing", title: "Billing & payments", detail: "Rent, water charges, receipts and statements", icon: "card" },
  { id: "maintenance", title: "Maintenance & service", detail: "Requests, assignments and follow-up", icon: "wrench" },
  { id: "payouts", title: "Payouts & approvals", detail: "Owner payouts, approvals and statements", icon: "receipt" },
  { id: "reports", title: "Reports & audit trail", detail: "Portfolio reporting and activity history", icon: "chart" },
] as const;

export const FOOTER_COPY = {
  description: "Property operations for estates, apartments, commercial and mixed-use portfolios across Kenya.",
  links: [
    { id: "workspaces", label: "Workspaces", href: "/#portals" },
    { id: "plans", label: "Plans", href: "/pricing" },
    { id: "support", label: "Support", href: "mailto:enterprise@calqulusrms.com" },
    { id: "privacy", label: "Privacy", href: "/legal?tab=privacy" },
    { id: "terms", label: "Terms", href: "/legal?tab=terms" },
  ],
} as const;
