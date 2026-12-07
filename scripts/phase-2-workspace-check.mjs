import { readFileSync, existsSync } from 'node:fs';

const read = (path) => readFileSync(path, 'utf8');
const layouts = [
  'src/features/agency/components/AgencyLayout.tsx',
  'src/features/manager/components/ManagerLayout.tsx',
  'src/features/landlord/components/LandlordLayout.tsx',
  'src/features/tenant-portal/components/TenantLayout.tsx',
  'src/features/webhost/components/WebhostLayout.tsx',
];
const api = read('src/shared/components/workspace/index.ts');
const shell = read('src/shared/components/layout/PortalDeskShell.tsx');
const webhost = read('src/features/webhost/components/WebhostLayout.tsx');
const tokens = read('src/shared/theme/tokens.ts');
const checks = [
  ['canonical workspace shell export', api.includes('PortalDeskShell')],
  ['shared page and state primitives exported', ['PageHeader', 'EmptyState', 'ErrorState', 'LoadingState', 'Card', 'Table', 'Tabs', 'Dialog', 'Drawer'].every((name) => api.includes(name))],
  ['all five portal layouts use canonical API', layouts.every((path) => read(path).includes('from "@/shared/components/workspace"'))],
  ['navigation remains permission-filtered', shell.includes('item.permission as PermissionKey') && shell.includes('navPrefiltered ? group.items')],
  ['active navigation semantics retained', shell.includes('aria-current={active ? "page" : undefined}')],
  ['mobile menu state is exposed', shell.includes('aria-expanded={sidebarOpen}') && shell.includes('aria-controls="portal-workspace-sidebar"')],
  ['platform admin permission checks retained', webhost.includes('hasWebhostPermission') && webhost.includes('navPrefiltered')],
  ['five Phase 1 portal identities retained', ['#102D4D', '#8B2342', '#1769D2', '#0D9488', '#7043B8'].every((value) => tokens.includes(value))],
  ['Phase 2 tests and reports present', existsSync('src/test/sharedWorkspacePhase2.test.ts') && existsSync('docs/design-system/PHASE_2_SHARED_WORKSPACE_AUDIT_2026-12-06.md') && existsSync('docs/design-system/PHASE_2_SHARED_WORKSPACE_IMPLEMENTATION_2026-12-06.md')],
];
let failed = false;
for (const [label, passed] of checks) {
  process.stdout.write(`${passed ? 'PASS' : 'FAIL'} ${label}\n`);
  if (!passed) failed = true;
}
if (failed) process.exit(1);
process.stdout.write(`Phase 2 workspace source check: ${checks.length}/${checks.length} passed\n`);
