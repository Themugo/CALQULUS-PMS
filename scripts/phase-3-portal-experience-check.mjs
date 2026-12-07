import { readFileSync, existsSync } from 'node:fs';

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const checks = [
  ['shared shell uses portal accent for selected dark-sidebar navigation', read('src/shared/components/layout/PortalDeskShell.tsx').includes('bg-[var(--portal-accent)]') && !read('src/shared/components/layout/PortalDeskShell.tsx').includes('from-teal-500 to-teal-600')],
  ['Agency uses shared workspace shell', read('src/features/agency/components/AgencyLayout.tsx').includes('PortalDeskShell')],
  ['Manager uses shared workspace shell', read('src/features/manager/components/ManagerLayout.tsx').includes('PortalDeskShell')],
  ['Landlord uses shared workspace shell', read('src/features/landlord/components/LandlordLayout.tsx').includes('PortalDeskShell')],
  ['Tenant uses shared workspace shell', read('src/features/tenant-portal/components/TenantLayout.tsx').includes('PortalDeskShell')],
  ['Platform Admin uses shared workspace shell', read('src/features/webhost/components/WebhostLayout.tsx').includes('PortalDeskShell')],
  ['Platform Admin remains restricted to webhost route configuration', read('src/app/routes.ts').includes('path: "/webhost", element: WebhostDashboard, protected: true')],
  ['Tenant records remain keyed by tenant_id', read('src/features/tenant-portal/pages/TenantPortal.tsx').includes('userRole?.tenant_id')],
  ['Landlord portfolio begins from landlord_user_id ownership links', read('src/features/landlord/hooks/useLandlordPortfolio.ts').includes('.eq("landlord_user_id", userId)')],
  ['Manager dashboard retains scoped stats fetch', read('src/features/dashboard/pages/Dashboard.tsx').includes('fetchManagerDashboardStats(managerId!, statsScope)')],
  ['Agency dashboard retains authenticated portfolio snapshot', read('src/features/agency/lib/useAgencyPortfolio.ts').includes('get_agency_portfolio_snapshot')],
  ['All five Phase 3 portal audit documents exist', ['AGENCY','PROPERTY_MANAGER','LANDLORD','TENANT','PLATFORM_ADMIN'].every((name) => existsSync(new URL(`../docs/portals/${name}_PHASE_3_AUDIT.md`, import.meta.url)))],
];

let failed = 0;
for (const [label, pass] of checks) {
  process.stdout.write(`${pass ? 'PASS' : 'FAIL'} ${label}\n`);
  if (!pass) failed += 1;
}
process.stdout.write(`\n${checks.length - failed}/${checks.length} checks passed.\n`);
if (failed) process.exitCode = 1;
