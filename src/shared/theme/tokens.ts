/**
 * CALQULUS PMS design tokens — TypeScript source of truth.
 * Keep hex values in sync with CSS variables in src/index.css.
 *
 * Master redesign foundation:
 *   White / mist — dominant application surfaces
 *   Navy          — brand chrome (header, sidebar, footer), not page fill
 *   Interactive   — professional blue for buttons, links, focus
 *   Portal accents — 2px identity only, not separate design systems
 *   Green / amber / red — success / warning / danger only
 *
 * Outfit stays. Do not switch to Inter.
 * Desks stay light. Never fill pages with black or deep navy.
 */

export const CALQULUS_BRAND = {
  name: "CALQULUS",
  product: "CALQULUS PMS",
  iconFamily: "lucide-react",
} as const;

export const CALQULUS_COLOR = {
  /** Interactive blue — buttons, links, focus, selected controls. */
  primary: "#0074E6",
  /** Brand-board blue — used for logo/atmosphere; interactive blue stays accessible. */
  brandBlue: "#0284FF",
  /** Brand-board lime — logo roof gradient terminus only, never UI chrome. */
  brandLime: "#84CC16",
  primaryHover: "#0068C9",
  primaryActive: "#00549F",
  accent: "#06B6D4",

  /** Navy identity — chrome only, never a page fill. `navyDeep` is
      remapped to the mid step with navySecondary; the 950 hex stays
      out of the brand chrome. */
  navyDeep: "#0A2540",
  navyPrimary: "#0A2540",
  navySecondary: "#123B5D",
  /** Navy 600 step used for platform chrome and supporting identity surfaces. */
  navy600: "#1F557A",

  white: "#FFFFFF",
  secondary: "#F1F5F9",
  success: "#2F8061",
  warning: "#A66A16",
  danger: "#B94A48",
  info: "#3B82F6",

  /** Atmosphere on navy chrome only. */
  glow: "#0284FF",
  /** Reserved spark — not used as chrome. */
  spark: "#FFF4DF",

  background: "#F1F5F9",
  surface: "#FFFFFF",
  surfaceElevated: "#F6F8FB",

  textPrimary: "#0F2942",
  textSecondary: "#64748B",
  textMuted: "#5F6E84",

  border: "#E2E8F0",
  focus: "#0074E6",
} as const;

/**
 * Portal identity accents — thin identity chrome only.
 * Not a second design system. Public and authenticated desks stay light; portal accents distinguish each role.
 * Status colour (success / warning / danger) is never replaced by these.
 */
export const CALQULUS_PORTAL_ACCENT = {
  manager: {
    id: "manager",
    label: "Garnet",
    hex: "#8B2342",
  },
  landlord: {
    id: "landlord",
    label: "Premium Blue",
    hex: "#1769D2",
  },
  agency: {
    id: "agency",
    label: "Deep Navy",
    hex: "#102D4D",
  },
  tenant: {
    id: "tenant",
    label: "Teal",
    hex: "#0D9488",
  },
  platform_admin: {
    id: "platform_admin",
    label: "Premium Purple",
    hex: "#7043B8",
  },
} as const;

/** Semantic status colours never inherit a portal identity accent. */
export const CALQULUS_SEMANTIC = {
  success: { foreground: "#2F8061", text: "#047857", surface: "#E8FAF3" },
  warning: { foreground: "#A66A16", text: "#B45309", surface: "#FFF7E6" },
  danger: { foreground: "#B94A48", text: "#B91C1C", surface: "#FEF2F2" },
  info: { foreground: "#3B82F6", text: "#1D4ED8", surface: "#EFF6FF" },
} as const;

/** Shared type scale. Outfit is self-hosted in public/fonts. */
export const CALQULUS_TYPOGRAPHY = {
  family: { sans: '"Outfit", system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif', heading: '"Outfit", system-ui, sans-serif', mono: '"JetBrains Mono", "Fira Code", monospace' },
  weight: { regular: 400, medium: 500, semibold: 600, bold: 700 },
  size: { xs: "0.75rem", sm: "0.875rem", base: "0.9375rem", md: "1rem", lg: "1.125rem", xl: "1.25rem", "2xl": "1.5rem", "3xl": "1.875rem" },
  lineHeight: { tight: 1.25, snug: 1.35, normal: 1.5, relaxed: 1.65 },
} as const;

export const CALQULUS_BREAKPOINT = {
  sm: "640px", md: "768px", lg: "1024px", xl: "1280px", "2xl": "1536px",
} as const;

export const CALQULUS_SURFACE = {
  canvas: "#F1F5F9", canvasSoft: "#EAF2F8", canvasMuted: "#E2E8F0",
  surface: "#FFFFFF", surfaceRaised: "#FFFFFF", surfaceSoft: "#F8FAFC",
  border: "#E2E8F0", borderStrong: "#CBD5E1", borderSoft: "#EDF2F7",
  disabled: "#F1F5F9",
} as const;

/** PWA chrome matches navy identity, not a light browser default. */
export const CALQULUS_PWA = {
  themeColor: CALQULUS_COLOR.navyPrimary,
  backgroundColor: CALQULUS_COLOR.background,
} as const;

/**
 * Dark mode is classified dormant: the toggle may persist a preference,
 * but production UI always renders the light token set for desks.
 * Marketing chrome is navy by class, not by `.dark`.
 */
export const CALQULUS_DARK_MODE = {
  status: "dormant",
  productionExperience: "light-desk",
  marketingChrome: "navy-mid",
  cssStrategy: "light-mirror",
} as const;

export const CALQULUS_SPACE = {
  1: "0.25rem",
  2: "0.5rem",
  3: "0.75rem",
  4: "1rem",
  5: "1.25rem",
  6: "1.5rem",
  8: "2rem",
  10: "2.5rem",
  12: "3rem",
} as const;

export const CALQULUS_RADIUS = {
  sm: "0.375rem",
  md: "0.5rem",
  lg: "0.75rem",
  card: "0.75rem",
} as const;

/** Shadows tint with navy. No decorative glow. */
export const CALQULUS_SHADOW = {
  none: "none",
  card: "0 1px 2px rgba(16, 42, 67, 0.05)",
  elevated: "0 8px 24px rgba(16, 42, 67, 0.08)",
  modal: "0 20px 50px rgba(16, 42, 67, 0.12)",
} as const;

export const CALQULUS_ICON = {
  xs: "h-3 w-3",
  sm: "h-3.5 w-3.5",
  md: "h-4 w-4",
  lg: "h-5 w-5",
} as const;

/** CSS class names for the global type scale in src/index.css. */
export const CALQULUS_TYPE = {
  pageTitle: "type-page-title",
  sectionTitle: "type-section-title",
  cardTitle: "type-card-title",
  /** H4 (16-18px) - a subsection heading nested inside a card/section. */
  subTitle: "type-subtitle",
  metric: "type-metric",
  body: "type-body",
  meta: "type-meta",
  label: "type-label",
} as const;

/** Shared field chrome — label / control / helper / error. */
export const CALQULUS_FIELD = {
  label: "type-label",
  helper: "text-sm text-muted-foreground",
  error: "text-sm font-medium text-destructive",
  control:
    "flex h-10 w-full rounded-md border border-input bg-surface px-3 py-2 text-sm text-foreground ring-offset-background placeholder:text-muted-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50 aria-invalid:border-destructive aria-invalid:ring-destructive",
} as const;
