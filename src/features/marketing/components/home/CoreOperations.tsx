import { Building2, CreditCard, Receipt, Users, Wrench, BarChart3, type LucideIcon } from "lucide-react";
import { CORE_OPERATIONS, CORE_OPERATIONS_SECTION, PUBLIC_EYEBROW, PUBLIC_WRAP } from "@/features/marketing/homeContent";

const OPERATION_ICONS: Record<string, LucideIcon> = {
  building: Building2,
  users: Users,
  card: CreditCard,
  wrench: Wrench,
  receipt: Receipt,
  chart: BarChart3,
};

export function CoreOperations() {
  return (
    <section id="operations" className="scroll-mt-20 bg-[var(--public-white)] pb-11 pt-10 sm:pb-14 sm:pt-[52px] lg:pb-[70px] lg:pt-16">
      <div className={`${PUBLIC_WRAP} grid gap-[22px] lg:grid-cols-[292px_minmax(0,1fr)] lg:items-start lg:gap-14`}>
        <div className="max-w-[520px]">
          <p className={`${PUBLIC_EYEBROW} text-[var(--public-teal-ink)]`}>
            <span aria-hidden="true" className="h-0.5 w-[18px] shrink-0 rounded-full bg-[var(--public-teal)]" />
            {CORE_OPERATIONS_SECTION.eyebrow}
          </p>
          <h2 className="mt-2.5 text-balance font-heading text-[26px] font-semibold leading-[1.1] tracking-[-0.032em] text-[var(--public-navy)] sm:text-[30px] lg:mt-3 lg:text-[34px]">
            {CORE_OPERATIONS_SECTION.title}
          </h2>
          <p className="mt-2.5 text-sm leading-[1.55] text-[var(--public-muted)] lg:mt-3">{CORE_OPERATIONS_SECTION.lede}</p>
        </div>

        <ul className="grid list-none grid-cols-2 p-0 lg:grid-cols-3">
          {CORE_OPERATIONS.map((item) => {
            const Icon = OPERATION_ICONS[item.icon] ?? Building2;
            return (
              <li
                key={item.id}
                className="min-w-0 border-t border-[var(--public-line)] pb-4 pr-3 pt-3.5 even:border-l even:border-[var(--public-line)] even:pl-3.5 lg:border-l lg:px-5 lg:pb-5 lg:pt-[18px] lg:even:pl-5"
              >
                <Icon className="h-5 w-5 text-[var(--public-teal)]" strokeWidth={1.75} aria-hidden />
                <h3 className="mt-2.5 font-heading text-sm font-semibold tracking-[-0.005em] text-[var(--public-navy)] lg:mt-3 lg:text-[14.5px]">
                  {item.title}
                </h3>
                <p className="mt-1 text-[12.5px] leading-[1.5] text-[var(--public-muted)] lg:text-[13px]">{item.detail}</p>
              </li>
            );
          })}
        </ul>
      </div>
    </section>
  );
}
