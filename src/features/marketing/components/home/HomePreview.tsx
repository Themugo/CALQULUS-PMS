import {
  BarChart3,
  Building2,
  CreditCard,
  FileText,
  Home,
  Layers,
  LayoutDashboard,
  Receipt,
  Users,
  Wrench,
  type LucideIcon,
} from "lucide-react";
import calqulusMark from "@/assets/branding/calqulus-property-mark.svg";
import { HOME_HERO } from "@/features/marketing/homeContent";

const SIDEBAR_GROUPS: Array<{ label: string; items: Array<{ label: string; icon: LucideIcon; active?: boolean }> }> = [
  { label: "Overview", items: [{ label: "Dashboard", icon: LayoutDashboard, active: true }] },
  { label: "Portfolio", items: [{ label: "Properties", icon: Building2 }, { label: "Units", icon: Layers }] },
  { label: "Occupancy", items: [{ label: "Leases", icon: FileText }, { label: "Tenants", icon: Users }] },
  { label: "Collections", items: [{ label: "Billing", icon: CreditCard }, { label: "Statements", icon: Receipt }] },
  { label: "Operations", items: [{ label: "Maintenance", icon: Wrench }, { label: "Reports", icon: BarChart3 }] },
];

const TILES: Array<{ label: string; icon: LucideIcon; width: string }> = [
  { label: "Properties", icon: Building2, width: "64%" },
  { label: "Tenancies", icon: Users, width: "78%" },
  { label: "Collections", icon: CreditCard, width: "56%" },
];

const CHART_BARS = [34, 48, 41, 61, 52, 76, 67, 88, 72, 96, 80, 100];

const WORK_QUEUE: Array<{ label: string; state: string; dot: string }> = [
  { label: "Lease renewal", state: "Review", dot: "bg-[#C08A37]" },
  { label: "Rent allocation", state: "Ready", dot: "bg-[#0E8F80]" },
  { label: "Maintenance request", state: "Open", dot: "bg-[#3F8FBF]" },
  { label: "Owner payout", state: "Approval", dot: "bg-[#7B8FA0]" },
];

const PHONE_ITEMS: Array<{ label: string; icon: LucideIcon }> = [
  { label: "Payments", icon: CreditCard },
  { label: "Receipts", icon: Receipt },
  { label: "Requests", icon: Wrench },
  { label: "Documents", icon: FileText },
];

function AppWindow() {
  return (
    <div
      role="img"
      aria-label="Illustrative CALQULUS portfolio workspace showing properties, tenancies, collections and a work queue"
      className="hidden overflow-hidden rounded-[14px] border border-white/45 bg-[#F3F7F9] shadow-[0_50px_90px_-30px_rgba(0,0,0,0.62),0_0_0_1px_rgba(8,31,48,0.25)] sm:block"
    >
      <div className="flex h-[34px] items-center gap-2 bg-[#0A2233] px-3 text-[10.5px] font-semibold tracking-[0.1em] text-[#C9DBE6]">
        <img src={calqulusMark} alt="" className="h-[15px] w-[15px]" />
        <span>CALQULUS</span>
        <span className="opacity-40">/</span>
        <span>Portfolio workspace</span>
      </div>
      <div className="grid min-h-[318px] grid-cols-[150px_minmax(0,1fr)]">
        <aside className="bg-[#0C293C] px-2.5 pb-3.5 pt-3 text-[#A9C2D2]">
          {SIDEBAR_GROUPS.map((group) => (
            <div key={group.label}>
              <p className="mx-1.5 mb-1 mt-3 text-[9.5px] font-semibold uppercase tracking-[0.14em] text-[#7D9DB2] first:mt-0.5">
                {group.label}
              </p>
              {group.items.map((item) => {
                const Icon = item.icon;
                return (
                  <p
                    key={item.label}
                    className={`flex items-center gap-1.5 rounded-md px-1.5 py-[5px] text-[11px] leading-[1.2] ${
                      item.active
                        ? "bg-[rgba(0,201,167,0.16)] text-white shadow-[inset_2px_0_0_var(--public-mint)]"
                        : ""
                    }`}
                  >
                    <Icon className="h-3 w-3 shrink-0 opacity-85" strokeWidth={2} aria-hidden />
                    {item.label}
                  </p>
                );
              })}
            </div>
          ))}
        </aside>

        <div className="min-w-0 px-4 pb-4 pt-3.5">
          <div className="flex items-start justify-between gap-2.5">
            <div>
              <p className="text-[9.5px] font-bold uppercase tracking-[0.16em] text-[var(--public-teal-ink)]">
                Portfolio workspace
              </p>
              <p className="mt-1 text-base font-semibold tracking-[-0.02em] text-[var(--public-navy)]">Operations overview</p>
              <p className="mt-0.5 text-[11px] text-[#6C8294]">Properties, tenancies and financial activity</p>
            </div>
            <span className="shrink-0 rounded-md border border-[#CFE0E7] bg-white px-2 py-[3px] text-[10px] font-semibold text-[#3F5465]">
              Manager workspace
            </span>
          </div>

          <div className="mt-3 grid grid-cols-3 gap-2">
            {TILES.map(({ label, icon: Icon, width }) => (
              <div key={label} className="min-w-0 rounded-[9px] border border-[#DFE9EE] bg-white px-2.5 pb-2.5 pt-2">
                <Icon className="h-[13px] w-[13px] text-[var(--public-teal)]" strokeWidth={2} aria-hidden />
                <p className="mt-1.5 truncate text-[11px] font-semibold text-[var(--public-navy)]">{label}</p>
                <div className="mt-2 h-[3px] overflow-hidden rounded-full bg-[#E4EEF2]">
                  <span className="block h-full rounded-full bg-[#7BCFC0]" style={{ width }} />
                </div>
              </div>
            ))}
          </div>

          <div className="mt-2 grid grid-cols-[1.2fr_0.8fr] gap-2">
            <div className="min-w-0 rounded-[9px] border border-[#DFE9EE] bg-white px-2.5 py-2.5">
              <div className="flex items-center justify-between gap-2">
                <span className="text-[11px] font-semibold text-[var(--public-navy)]">Collections</span>
                <span className="text-[9.5px] font-semibold uppercase tracking-[0.08em] text-[#8497A6]">Illustrative</span>
              </div>
              <div className="mt-2.5 flex h-[62px] items-end gap-1 border-b border-[#E7EFF3] pb-px" aria-hidden>
                {CHART_BARS.map((height, index) => (
                  <span
                    key={index}
                    className="flex-1 rounded-t-[2px] bg-[linear-gradient(180deg,#5FC9B5,#0E8F80)]"
                    style={{ height: `${height}%` }}
                  />
                ))}
              </div>
              <div className="mt-1.5 flex justify-between gap-2 text-[9.5px] text-[#8497A6]">
                <span>Rent &amp; charges</span>
                <span>M-Pesa · Paystack</span>
              </div>
            </div>

            <div className="min-w-0 rounded-[9px] border border-[#DFE9EE] bg-white px-2.5 py-2.5">
              <div className="flex items-center justify-between gap-2">
                <span className="text-[11px] font-semibold text-[var(--public-navy)]">Work queue</span>
                <span className="text-[9.5px] font-semibold uppercase tracking-[0.08em] text-[#8497A6]">Today</span>
              </div>
              <ul className="mt-2 list-none p-0">
                {WORK_QUEUE.map((task, index) => (
                  <li
                    key={task.label}
                    className={`flex items-center gap-1.5 py-[5px] text-[10.5px] text-[#3F5465] ${
                      index === 0 ? "" : "border-t border-[#EDF3F6]"
                    }`}
                  >
                    <span className={`h-1.5 w-1.5 shrink-0 rounded-full ${task.dot}`} aria-hidden />
                    <span className="min-w-0 flex-1 truncate">{task.label}</span>
                    <em className="shrink-0 rounded bg-[#EEF4F7] px-1.5 py-0.5 text-[9.5px] font-semibold not-italic text-[#5B7080]">
                      {task.state}
                    </em>
                  </li>
                ))}
              </ul>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

function PhoneMock() {
  return (
    <div
      role="img"
      aria-label="Illustrative CALQULUS tenant workspace on a phone"
      className="relative z-10 mx-auto w-[152px] rounded-[22px] border-[5px] border-[#061826] bg-[#F4F8FA] px-2.5 pb-3 pt-2.5 shadow-[0_26px_50px_-14px_rgba(0,0,0,0.6)] sm:absolute sm:-bottom-[160px] sm:right-1.5 sm:mx-0 sm:w-[116px] lg:-bottom-[176px] lg:right-2 lg:w-[126px]"
    >
      <div className="mx-auto mb-2 h-1 w-[34px] rounded-full bg-[#C9D6DE]" />
      <div className="flex items-center gap-1 text-[9.5px] font-bold tracking-[0.08em] text-[var(--public-navy)]">
        <img src={calqulusMark} alt="" className="h-3 w-3 sm:h-[11px] sm:w-[11px]" />
        <span>CALQULUS</span>
      </div>
      <p className="mt-1.5 text-[12px] font-bold leading-tight tracking-[-0.01em] text-[var(--public-navy)] sm:text-[11px]">
        Tenant workspace
      </p>
      <p className="text-[10px] text-[#6C8294]">Rent, receipts &amp; requests</p>
      <ul className="mt-2 list-none p-0">
        {PHONE_ITEMS.map(({ label, icon: Icon }) => (
          <li
            key={label}
            className="mt-1 flex items-center gap-1.5 rounded-md border border-[#E4EDF1] bg-white px-1.5 py-[5px] text-[10px] font-semibold text-[#3F5465] sm:text-[9.5px]"
          >
            <Icon className="h-2.5 w-2.5 shrink-0 text-[var(--public-teal)]" strokeWidth={2.2} aria-hidden />
            {label}
          </li>
        ))}
      </ul>
      <div className="mx-auto mt-1.5 h-1 w-5 rounded-full bg-[#C9D6DE]" />
    </div>
  );
}

/** Faithful, labelled product preview — an illustration of the real workspace, never live figures. */
export function HomePreview() {
  return (
    <div className="relative w-full max-w-[640px] sm:pb-[118px] lg:justify-self-end lg:pb-[130px]">
      <div className="relative">
        <AppWindow />
        <PhoneMock />
      </div>
      <p className="mt-4 max-w-[280px] text-center text-[11px] tracking-[0.02em] text-[#D6E6F0]/75 sm:mx-0 sm:mt-10 sm:text-left">
        {HOME_HERO.caption}
      </p>
    </div>
  );
}
