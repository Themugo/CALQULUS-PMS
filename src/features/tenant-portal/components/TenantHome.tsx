import { format, isValid, parseISO } from "date-fns";
import type { ReactNode } from "react";
import { Link } from "react-router-dom";
import {
  AlertTriangle,
  ArrowDownRight,
  ArrowRight,
  Bell,
  Building2,
  CalendarDays,
  CheckCircle2,
  ChevronRight,
  CreditCard,
  FileText,
  Receipt,
  ScrollText,
  ShieldCheck,
  WalletCards,
  Wrench,
} from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { TENANT_OPS_ROUTES, TENANT_ROUTES } from "@/features/tenant-portal/lib/tenantPaths";
import { cn } from "@/shared/lib/utils";

type ActivityItem = {
  id: string;
  label: string;
  detail: string;
};

type MaintenanceItem = {
  id?: string;
  title: string;
  status: string;
  href: string;
};

type NoticeItem = {
  id: string;
  notice_type: string;
  title: string;
  created_at: string;
  unread: boolean;
};

interface TenantHomeProps {
  greeting: string;
  firstName: string;
  propertyName: string | null;
  unit: string | null;
  propertyImage: string | null;
  propertyType: string | null;
  unitBedrooms: number | null;
  amountDue: number;
  dueDate: string | null;
  overdue: boolean;
  formatCurrency: (amount: number) => string;
  onPayRent: () => void;
  payDisabled?: boolean;
  maintenanceOpen?: number;
  activeMaintenance?: MaintenanceItem[];
  recentNotices?: NoticeItem[];
  recentActivity: ActivityItem[];
  leaseSummary?: {
    startDate: string | null;
    endDate: string | null;
    monthlyRent: number | null;
    status: string | null;
  } | null;
  lastPayment?: {
    amount: number;
    paidDate: string;
    invoiceNumber: string;
  } | null;
}

const SHORTCUTS = [
  { label: "Payments", href: TENANT_ROUTES.payments, icon: WalletCards, description: "Invoices and balances" },
  { label: "Maintenance", href: TENANT_ROUTES.maintenance, icon: Wrench, description: "Report and track repairs" },
  { label: "Documents", href: TENANT_ROUTES.documents, icon: FileText, description: "Your tenancy files" },
  { label: "Receipts", href: TENANT_ROUTES.receipts, icon: Receipt, description: "Confirmed payments" },
] as const;

const NOTICE_LABEL: Record<string, string> = {
  rent_increase: "Rent notice",
  eviction_warning: "Important notice",
  rule_violation: "Important notice",
  entry_notice: "Maintenance entry",
  maintenance_entry: "Maintenance entry",
  lease_renewal: "Lease renewal",
  general: "Building notice",
  arrears_demand: "Payment notice",
};

function displayDate(value: string | null | undefined) {
  if (!value) return null;
  const date = parseISO(value);
  return isValid(date) ? format(date, "d MMM yyyy") : null;
}

function StatusPill({ children, tone = "neutral" }: { children: ReactNode; tone?: "success" | "warning" | "danger" | "neutral" | "info" }) {
  const tones = {
    success: "bg-[#D1FAE5] text-[#065F46] ring-[#A7F3D0]",
    warning: "bg-amber-100 text-amber-800 ring-amber-200",
    danger: "bg-rose-100 text-rose-800 ring-rose-200",
    info: "bg-[#E0F2FE] text-[#075985] ring-[#BAE6FD]",
    neutral: "bg-slate-100 text-slate-700 ring-slate-200",
  };
  return <span className={cn("inline-flex items-center rounded-full px-2.5 py-1 text-xs font-semibold ring-1 ring-inset", tones[tone])}>{children}</span>;
}

export default function TenantHome({
  greeting,
  firstName,
  propertyName,
  unit,
  propertyImage,
  propertyType,
  unitBedrooms,
  amountDue,
  dueDate,
  overdue,
  formatCurrency,
  onPayRent,
  payDisabled = false,
  maintenanceOpen = 0,
  activeMaintenance = [],
  recentNotices = [],
  recentActivity,
  leaseSummary,
  lastPayment,
}: TenantHomeProps) {
  const hasBalance = amountDue > 0;
  const homeLine = [propertyName, unit ? `Unit ${unit}` : null].filter(Boolean).join(" · ") || "Your home";
  const unreadCount = recentNotices.filter((notice) => notice.unread).length;
  const urgentItems = [
    ...(hasBalance ? [{ key: "rent", title: overdue ? "Overdue rent" : "Rent payment due", detail: `${formatCurrency(amountDue)} remains outstanding`, href: TENANT_ROUTES.payments, action: "Pay now", icon: CreditCard, tone: overdue ? "danger" as const : "warning" as const }] : []),
    ...(maintenanceOpen > 0 ? [{ key: "maintenance", title: "Maintenance in progress", detail: `${maintenanceOpen} open request${maintenanceOpen === 1 ? "" : "s"} need tracking`, href: TENANT_ROUTES.maintenance, action: "View", icon: Wrench, tone: "warning" as const }] : []),
    ...(unreadCount > 0 ? [{ key: "notices", title: "Unread notices", detail: `${unreadCount} notice${unreadCount === 1 ? "" : "s"} to review`, href: TENANT_OPS_ROUTES.inbox, action: "Review", icon: Bell, tone: "info" as const }] : []),
  ];
  const startDate = displayDate(leaseSummary?.startDate);
  const endDate = displayDate(leaseSummary?.endDate);

  return (
    <div className="mx-auto w-full max-w-[1600px] space-y-5 pb-4 pt-2 md:space-y-6 md:pt-4">
      <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
        <div className="min-w-0">
          <p className="text-sm font-medium text-muted-foreground">{greeting}, <span className="capitalize">{firstName}</span></p>
          <h1 className="mt-1 text-2xl font-bold tracking-tight text-foreground sm:text-3xl">Your tenant dashboard</h1>
          <p className="mt-1 text-sm text-muted-foreground">Your home, payments and requests at a glance.</p>
        </div>
        <Link to={TENANT_OPS_ROUTES.inbox} className="inline-flex min-h-10 items-center gap-2 self-start rounded-xl border border-border bg-card px-3 text-sm font-medium text-foreground shadow-sm transition hover:bg-muted/60 sm:self-auto">
          <Bell className="h-4 w-4 text-[var(--portal-accent)]" />
          Inbox
          {unreadCount > 0 ? <StatusPill tone="danger">{unreadCount} new</StatusPill> : null}
          <ArrowRight className="h-4 w-4 text-muted-foreground" />
        </Link>
      </header>

      <div className="grid min-w-0 grid-cols-1 items-start gap-5 xl:grid-cols-[minmax(0,1.45fr)_minmax(340px,1fr)] xl:gap-6">
        <div className="min-w-0 space-y-5 md:space-y-6">
          <section aria-labelledby="rent-overview-heading" className="relative isolate overflow-hidden rounded-2xl bg-gradient-to-br from-[#0b2946] via-[#0c3c52] to-[#075b68] p-5 text-white shadow-[0_18px_45px_rgba(8,47,73,0.18)] sm:p-6">
            <div className="pointer-events-none absolute -right-10 -top-12 h-52 w-52 rounded-full border-[28px] border-white/[0.055]" aria-hidden />
            <div className="pointer-events-none absolute -bottom-20 right-1/3 h-44 w-44 rounded-full bg-[#5EEAD4]/[0.08] blur-2xl" aria-hidden />
            <div className="relative flex flex-wrap items-center justify-between gap-3">
              <h2 id="rent-overview-heading" className="flex items-center gap-2.5 text-lg font-semibold tracking-tight sm:text-xl">
                <span className="flex h-9 w-9 items-center justify-center rounded-xl bg-white/10 ring-1 ring-white/15"><CreditCard className="h-5 w-5 text-[#99F6E4]" /></span>
                Rent overview
              </h2>
              <StatusPill tone={overdue ? "danger" : hasBalance ? "warning" : "success"}>{overdue ? "Overdue" : hasBalance ? "Payment due" : "Up to date"}</StatusPill>
            </div>
            <div className="relative mt-5 grid gap-5 md:grid-cols-[minmax(0,1fr)_minmax(180px,.55fr)] md:items-end">
              <div className="min-w-0">
                <p className="text-sm text-white/75">{hasBalance ? "Outstanding balance" : "Current balance"}</p>
                <p className="amount-display mt-1 break-words text-3xl font-bold tracking-tight sm:text-4xl">{formatCurrency(amountDue)}</p>
                <div className="mt-3 flex flex-wrap items-center gap-x-2 gap-y-1 text-sm text-white/80">
                  <CalendarDays className="h-4 w-4 text-[#99F6E4]" />
                  {displayDate(dueDate) ? <>Due {displayDate(dueDate)}{overdue ? <span className="font-semibold text-rose-200"> · Overdue</span> : null}</> : "No upcoming due date"}
                </div>
                <div className="mt-5 flex flex-col gap-2 sm:flex-row">
                  <Button onClick={onPayRent} disabled={payDisabled || !hasBalance} className="min-h-11 w-full border-0 bg-[var(--portal-accent)] font-semibold text-white shadow-lg shadow-black/20 hover:brightness-105 sm:w-auto">
                    <ArrowDownRight className="mr-2 h-4 w-4" /> {hasBalance ? "PAY RENT NOW" : "All payments up to date"}
                  </Button>
                  <Button asChild variant="outline" className="min-h-11 w-full border-white/35 bg-white/5 text-white hover:bg-white/15 hover:text-white sm:w-auto">
                    <Link to={TENANT_ROUTES.payments}><FileText className="mr-2 h-4 w-4" /> View invoices</Link>
                  </Button>
                </div>
              </div>
              <div className="grid grid-cols-2 gap-3 border-t border-white/15 pt-4 md:grid-cols-1 md:border-l md:border-t-0 md:pl-5 md:pt-0">
                <div>
                  <p className="text-xs font-medium uppercase tracking-wider text-white/55">Payment status</p>
                  <p className="mt-1 flex items-center gap-2 text-sm font-semibold">{hasBalance ? <AlertTriangle className="h-4 w-4 text-amber-200" /> : <CheckCircle2 className="h-4 w-4 text-[#6EE7B7]" />}{hasBalance ? "Balance outstanding" : "No balance due"}</p>
                </div>
                <div>
                  <p className="text-xs font-medium uppercase tracking-wider text-white/55">Last confirmed payment</p>
                  {lastPayment ? (
                    <>
                      <p className="mt-1 text-sm font-semibold">{formatCurrency(lastPayment.amount)}</p>
                      <p className="text-xs text-white/70">{displayDate(lastPayment.paidDate) ?? lastPayment.invoiceNumber}</p>
                      <Link to={TENANT_ROUTES.receipts} className="mt-1 inline-flex items-center gap-1 text-xs font-semibold text-[#99F6E4] hover:underline">View receipt <ArrowRight className="h-3 w-3" /></Link>
                    </>
                  ) : <p className="mt-1 text-sm font-semibold">No confirmed payment yet</p>}
                </div>
              </div>
            </div>
          </section>

          <section className="overflow-hidden rounded-2xl border border-border bg-card shadow-sm">
            <div className="flex items-center justify-between border-b border-border px-4 py-3.5 sm:px-5">
              <h2 className="flex items-center gap-2 text-base font-semibold"><Building2 className="h-5 w-5 text-[var(--portal-accent)]" /> My home</h2>
              <StatusPill tone="success">Tenant view</StatusPill>
            </div>
            <div className="grid gap-4 p-4 sm:grid-cols-[minmax(150px,.72fr)_minmax(0,1.3fr)] sm:p-5">
              {propertyImage ? (
                <div className="h-36 overflow-hidden rounded-xl bg-muted sm:h-full sm:min-h-36">
                  <img src={propertyImage} alt={propertyName ? `${propertyName} property` : "Your property"} className="h-full w-full object-cover" loading="lazy" />
                </div>
              ) : (
                <div className="flex h-28 items-center justify-center rounded-xl bg-gradient-to-br from-slate-100 to-[#F0FDFA] text-[#115E59] sm:h-full sm:min-h-36"><Building2 className="h-10 w-10 opacity-60" /></div>
              )}
              <div className="min-w-0">
                <p className="text-xs font-semibold uppercase tracking-wider text-muted-foreground">Your property</p>
                <h3 className="mt-1 break-words text-xl font-bold tracking-tight">{propertyName || "Property details"}</h3>
                <p className="mt-1 text-sm font-medium text-muted-foreground">{unit ? `Unit ${unit}` : "Unit details available in your tenancy"}</p>
                <div className="mt-3 flex flex-wrap gap-2">
                  {unitBedrooms ? <StatusPill>{unitBedrooms} bedrooms</StatusPill> : null}
                  {propertyType ? <StatusPill>{propertyType}</StatusPill> : null}
                  <StatusPill tone={leaseSummary?.status === "active" ? "success" : "neutral"}>{leaseSummary?.status === "active" ? "Active tenancy" : "Property linked"}</StatusPill>
                </div>
                <div className="mt-4 flex flex-wrap items-center gap-2 text-sm text-muted-foreground">
                  <ShieldCheck className="h-4 w-4 text-[#047857]" />
                  Property information is shown from your tenant record.
                </div>
              </div>
            </div>
          </section>

          <section className="overflow-hidden rounded-2xl border border-border bg-card shadow-sm">
            <div className="flex items-center justify-between gap-3 border-b border-border px-4 py-3.5 sm:px-5">
              <h2 className="flex items-center gap-2 text-base font-semibold"><Receipt className="h-5 w-5 text-[var(--portal-accent)]" /> Recent activity</h2>
              <Link to={TENANT_ROUTES.receipts} className="inline-flex items-center gap-1 text-sm font-semibold text-[var(--portal-accent)] hover:underline">View receipts <ArrowRight className="h-4 w-4" /></Link>
            </div>
            {recentActivity.length === 0 ? (
              <div className="px-5 py-8 text-center">
                <Receipt className="mx-auto h-8 w-8 text-muted-foreground/50" />
                <p className="mt-2 text-sm font-medium">No recent payment activity</p>
                <p className="mt-1 text-xs text-muted-foreground">Confirmed payments and other activity will appear here.</p>
              </div>
            ) : (
              <ul className="divide-y divide-border">
                {recentActivity.slice(0, 5).map((item) => (
                  <li key={item.id} className="flex min-w-0 items-center gap-3 px-4 py-3.5 sm:px-5">
                    <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[#F0FDFA] text-[#115E59]"><CreditCard className="h-4 w-4" /></span>
                    <div className="min-w-0 flex-1">
                      <p className="truncate text-sm font-semibold">{item.label}</p>
                      <p className="truncate text-xs text-muted-foreground">{item.detail}</p>
                    </div>
                    <ChevronRight className="h-4 w-4 shrink-0 text-muted-foreground/60" />
                  </li>
                ))}
              </ul>
            )}
          </section>
        </div>

        <div className="min-w-0 space-y-5 md:space-y-6">
          <section className="overflow-hidden rounded-2xl border border-border bg-card shadow-sm">
            <div className={cn("flex items-center justify-between gap-3 border-b px-4 py-3.5 sm:px-5", urgentItems.length ? "border-rose-100 bg-rose-50/80" : "border-border bg-muted/25")}>
              <h2 className="flex items-center gap-2 text-base font-semibold"><AlertTriangle className={cn("h-5 w-5", urgentItems.length ? "text-rose-700" : "text-muted-foreground")} /> Needs your attention</h2>
              <StatusPill tone={urgentItems.length ? "danger" : "success"}>{urgentItems.length}</StatusPill>
            </div>
            {urgentItems.length === 0 ? (
              <div className="flex items-center gap-3 px-5 py-6">
                <CheckCircle2 className="h-6 w-6 shrink-0 text-[#047857]" />
                <div><p className="text-sm font-semibold">You are all caught up</p><p className="text-xs text-muted-foreground">No urgent tenant actions are currently reported.</p></div>
              </div>
            ) : (
              <ul className="divide-y divide-border">
                {urgentItems.map((item) => {
                  const Icon = item.icon;
                  return <li key={item.key} className="flex min-w-0 items-center gap-3 px-4 py-3.5 sm:px-5">
                    <span className={cn("flex h-10 w-10 shrink-0 items-center justify-center rounded-xl", item.tone === "danger" ? "bg-rose-100 text-rose-700" : item.tone === "warning" ? "bg-amber-100 text-amber-800" : "bg-[#E0F2FE] text-[#075985]")}><Icon className="h-5 w-5" /></span>
                    <div className="min-w-0 flex-1"><p className="text-sm font-semibold">{item.title}</p><p className="text-xs text-muted-foreground">{item.detail}</p></div>
                    <Button asChild size="sm" variant="outline" className="shrink-0"><Link to={item.href}>{item.action}</Link></Button>
                  </li>;
                })}
              </ul>
            )}
          </section>

          <section className="overflow-hidden rounded-2xl border border-border bg-card shadow-sm">
            <div className="flex items-center justify-between gap-3 border-b border-border px-4 py-3.5 sm:px-5">
              <h2 className="flex items-center gap-2 text-base font-semibold"><Wrench className="h-5 w-5 text-[var(--portal-accent)]" /> Maintenance</h2>
              <Link to={TENANT_ROUTES.maintenance} className="text-sm font-semibold text-[var(--portal-accent)] hover:underline">Report a problem</Link>
            </div>
            <div className="px-4 py-3 sm:px-5">
              <div className="mb-3 flex items-center justify-between"><p className="text-sm text-muted-foreground">Open requests</p><StatusPill tone={maintenanceOpen ? "warning" : "success"}>{maintenanceOpen} open</StatusPill></div>
              {activeMaintenance.length === 0 ? (
                <p className="rounded-xl bg-muted/35 px-3 py-4 text-sm text-muted-foreground">No active maintenance requests.</p>
              ) : (
                <ul className="divide-y divide-border">
                  {activeMaintenance.slice(0, 3).map((request, index) => (
                    <li key={request.id ?? `${request.title}-${index}`} className="flex min-w-0 items-center gap-3 py-3">
                      <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-muted text-muted-foreground"><FileText className="h-4 w-4" /></span>
                      <div className="min-w-0 flex-1"><p className="truncate text-sm font-semibold">{request.title}</p><p className="text-xs capitalize text-muted-foreground">{request.status.replace(/_/g, " ")}</p></div>
                      <Link to={request.href} className="shrink-0 text-xs font-semibold text-[var(--portal-accent)] hover:underline">View</Link>
                    </li>
                  ))}
                </ul>
              )}
            </div>
          </section>

          <section className="overflow-hidden rounded-2xl border border-border bg-card shadow-sm">
            <div className="flex items-center justify-between gap-3 border-b border-border px-4 py-3.5 sm:px-5">
              <h2 className="flex items-center gap-2 text-base font-semibold"><ScrollText className="h-5 w-5 text-[var(--portal-accent)]" /> My tenancy</h2>
              <Link to={TENANT_ROUTES.lease} className="inline-flex items-center gap-1 text-sm font-semibold text-[var(--portal-accent)] hover:underline">View lease <ArrowRight className="h-4 w-4" /></Link>
            </div>
            <dl className="divide-y divide-border px-4 sm:px-5">
              <div className="flex items-start justify-between gap-3 py-3"><dt className="flex items-center gap-2 text-sm text-muted-foreground"><CalendarDays className="h-4 w-4" /> Lease period</dt><dd className="text-right text-sm font-medium">{startDate && endDate ? `${startDate} – ${endDate}` : "View lease details"}</dd></div>
              <div className="flex items-center justify-between gap-3 py-3"><dt className="flex items-center gap-2 text-sm text-muted-foreground"><WalletCards className="h-4 w-4" /> Monthly rent</dt><dd className="text-sm font-semibold">{leaseSummary?.monthlyRent != null ? formatCurrency(leaseSummary.monthlyRent) : "—"}</dd></div>
              <div className="flex items-center justify-between gap-3 py-3"><dt className="flex items-center gap-2 text-sm text-muted-foreground"><ShieldCheck className="h-4 w-4" /> Lease status</dt><dd><StatusPill tone={leaseSummary?.status === "active" ? "success" : "neutral"}>{leaseSummary?.status ? leaseSummary.status.replace(/_/g, " ") : "Not available"}</StatusPill></dd></div>
            </dl>
          </section>

          <section className="overflow-hidden rounded-2xl border border-border bg-card shadow-sm">
            <div className="flex items-center justify-between gap-3 border-b border-border px-4 py-3.5 sm:px-5">
              <h2 className="flex items-center gap-2 text-base font-semibold"><Bell className="h-5 w-5 text-[var(--portal-accent)]" /> Notices & messages</h2>
              <Link to={TENANT_OPS_ROUTES.inbox} className="inline-flex items-center gap-1 text-sm font-semibold text-[var(--portal-accent)] hover:underline">Open inbox <ArrowRight className="h-4 w-4" /></Link>
            </div>
            {recentNotices.length === 0 ? (
              <p className="px-5 py-5 text-sm text-muted-foreground">No notices to display.</p>
            ) : (
              <ul className="divide-y divide-border">
                {recentNotices.slice(0, 3).map((notice) => (
                  <li key={notice.id} className="flex min-w-0 items-start gap-3 px-4 py-3.5 sm:px-5">
                    <span className={cn("mt-1 h-2.5 w-2.5 shrink-0 rounded-full", notice.unread ? "bg-[#0D9488]" : "bg-slate-300")} />
                    <div className="min-w-0 flex-1"><p className="text-sm font-semibold">{notice.title}</p><p className="mt-0.5 text-xs text-muted-foreground">{NOTICE_LABEL[notice.notice_type] ?? "Notice"}{displayDate(notice.created_at) ? ` · ${displayDate(notice.created_at)}` : ""}</p></div>
                    <Link to={TENANT_OPS_ROUTES.inbox} className="shrink-0 text-xs font-semibold text-[var(--portal-accent)] hover:underline">View</Link>
                  </li>
                ))}
              </ul>
            )}
          </section>

          <nav aria-label="Tenant quick links" className="grid grid-cols-2 gap-2">
            {SHORTCUTS.map((item) => {
              const Icon = item.icon;
              return <Link key={item.href} to={item.href} className="group flex min-h-[76px] min-w-0 flex-col justify-between rounded-xl border border-border bg-card p-3 shadow-sm transition hover:-translate-y-0.5 hover:border-[var(--portal-accent)]/40 hover:shadow-md">
                <Icon className="h-5 w-5 text-[var(--portal-accent)]" />
                <span className="min-w-0"><span className="block text-sm font-semibold">{item.label}</span><span className="block truncate text-[11px] text-muted-foreground">{item.description}</span></span>
              </Link>;
            })}
          </nav>
        </div>
      </div>
    </div>
  );
}
