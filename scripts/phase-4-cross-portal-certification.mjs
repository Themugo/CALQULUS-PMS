import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();
const read = (relative) => fs.readFileSync(path.join(root, relative), 'utf8');
const exists = (relative) => fs.existsSync(path.join(root, relative));
const checks = [
  ['property and tenancy lifecycle migration exists', exists('supabase/migrations/20260904000002_property_tenancy_operations_ecosystem.sql')],
  ['atomic lease transition and tenancy history are defined', (() => { const s = read('supabase/migrations/20260904000002_property_tenancy_operations_ecosystem.sql'); return s.includes('transition_lease_atomic') && s.includes('unit_tenancy_history') && s.includes('refresh_property_occupancy_atomic'); })()],
  ['financial billing canonical migration exists', exists('supabase/migrations/20260904000003_financial_billing_operations_ecosystem.sql')],
  ['financial position RPCs cover tenant, manager and landlord', (() => { const s = read('supabase/migrations/20260904000003_financial_billing_operations_ecosystem.sql'); return ['get_tenant_financial_position','get_manager_financial_position','get_landlord_financial_position','audit_financial_integrity'].every(x => s.includes(x)); })()],
  ['billing due-date and payment routing migration exists', exists('supabase/migrations/20260904000004_billing_due_payment_routing.sql')],
  ['water billing UI delegates to shared water workflow', read('src/features/agency/pages/AgencyWaterBilling.tsx').includes('features/water/pages/WaterBilling') && exists('src/features/water/pages/WaterBilling.tsx')],
  ['water reading and billing lifecycle migrations exist', exists('supabase/migrations/20260903000021_water_reading_lifecycle_atomic.sql') && exists('supabase/migrations/20260903000028_water_billing_lifecycle_atomic.sql')],
  ['maintenance request uses atomic creation and notification invocation', (() => { const s = read('src/features/tenant-portal/pages/TenantMaintenance.tsx'); return s.includes("rpc('create_maintenance_request_atomic'") && s.includes("invoke('send-maintenance-notification'"); })()],
  ['maintenance lifecycle migration exists', exists('supabase/migrations/20260903000022_maintenance_lifecycle_atomic.sql')],
  ['approval queue uses atomic decision procedures', (() => { const s = read('src/features/agency/pages/AgencyApprovals.tsx'); return ['review_agency_payment_evidence_atomic','decide_invoice_adjustment_request_atomic','transition_payout_request_atomic'].every(x => s.includes(x)); })()],
  ['payout requests use atomic lifecycle procedures', (() => { const s = read('src/features/agency/pages/AgencyPayouts.tsx'); return s.includes('create_payout_request_atomic') && s.includes('transition_payout_request_atomic'); })()],
  ['landlord payout view is scoped by landlord user id', read('src/features/landlord/hooks/useLandlordPayouts.ts').includes('.eq("landlord_user_id", user.id)')],
  ['tenant maintenance is scoped to authenticated tenant id', read('src/features/tenant-portal/pages/TenantMaintenance.tsx').includes('userRole?.tenant_id')],
  ['tenant vacation notices are scoped to tenant identity', read('src/features/tenant-portal/pages/TenantVacationNotices.tsx').includes(".eq('tenant_id', tenantInfo.id)")],
  ['Platform Admin remains protected under /webhost', read('src/app/routes.ts').includes('{ path: "/webhost", element: WebhostDashboard, protected: true }')],
  ['cross-role isolation audit and tests are present', exists('scripts/cross-role-isolation-audit.mjs') && exists('src/test/isolation/multi-tenant-rls-certification.test.ts')],
  ['payment duplicate and confirmed-payment protections have regression tests', exists('src/test/financial-integrity/duplicate-prevention.test.ts') && exists('src/test/confirmedPaymentProtection.test.ts')],
  ['notification retry controls and regression tests are present', exists('supabase/migrations/20260904000015_notification_retry_control.sql') && exists('src/test/notificationRetryControl.test.ts')],
  ['property, lease, billing, maintenance and payout workflow tests exist', ['src/test/propertyTenancyOperationsIntegrity.test.ts','src/test/integration/lease-workflow.test.ts','src/test/financialBillingOperationsIntegrity.test.ts','src/test/maintenanceProcurementCostControl.test.ts','src/test/ownerPayoutSettlementCenter.test.ts'].every(exists)],
];

let failed = 0;
for (const [label, ok] of checks) {
  console.log(`${ok ? 'PASS' : 'FAIL'} ${label}`);
  if (!ok) failed++;
}
console.log(`\nPHASE_4_CROSS_PORTAL_SOURCE_CHECK=${failed ? 'FAIL' : 'PASS'} (${checks.length - failed}/${checks.length})`);
if (failed) process.exit(1);
