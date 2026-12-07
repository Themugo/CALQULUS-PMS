# CALQULUS PMS Tenant Portal — Workflow Certification Matrix

**Date:** 6 December 2026  
**Status:** Source inventory and implementation checkpoint; runtime certification pending.

| Feature | Route | UI source | Backend/data source observed | Authorization / test status |
|---|---|---|---|---|
| Managed dashboard | `/portal` | `TenantPortal.tsx`, `TenantHome.tsx` | `tenants`, `invoices`, `leases`, `maintenance_requests`, `tenant_notices`, properties, units, tenant management context RPC | Tenant ID filters observed; live RLS and E2E not verified |
| Payments and bills | `/portal/payments` | Payment history and `TenantBillsHub` | invoices, payment flows, M-Pesa edge functions, Stripe checkout function | Existing secure flows retained; provider callbacks not live-tested |
| Lease / tenancy | `/portal/contracts` | `TenantContracts.tsx`, `useTenantContracts.ts` | lease/contracts hooks and related RPCs | Existing route retained; signing/renewal E2E not run |
| Maintenance | `/portal/maintenance` | `TenantMaintenance.tsx` | `maintenance_requests`, private maintenance media | Existing route retained; upload/status E2E not run |
| Receipts | `/portal/receipts` | `TenantReceipts.tsx` | payment/receipt records | Existing route retained; download permissions not runtime-tested |
| Documents | `/portal/documents` | `TenantDocuments.tsx` | tenant document data and storage | Existing route retained; private download tests not run |
| Inbox | `/portal/inbox` | `TenantInbox.tsx` | tenant messages/notices | Promoted to desktop navigation; read/reply E2E not run |
| Profile | `/portal/profile` | `TenantProfile.tsx` | profile data and account mutations | Existing route retained; sensitive-change verification not runtime-tested |
| Vacation notices | `/portal/vacation-notices` | `TenantVacationNotices.tsx` | tenant vacation notice records | Existing secondary route retained; E2E not run |
| Independent payments | `/portal` in independent mode | `OrphanTenantHome.tsx` | `orphan_payment_entries`, `record_orphan_payment_atomic`, `attach_orphan_payment_receipt_atomic` | Source uses authenticated user scoping; live RLS not verified |
| Independent condition evidence | `/portal` in independent mode | `OrphanTenantHome.tsx` | `move_condition_photos`, `add_tenant_condition_photo_atomic`, private `maintenance-photos` bucket | Object paths and signed URLs now used; live signed access not verified |
| Independent rental documents | `/portal` in independent mode | `OrphanTenantHome.tsx` | `tenant_personal_documents`, private `tenant-personal-documents` bucket | Existing private signed-download path retained; runtime not verified |
| Independent repair diary | `/portal` in independent mode | `OrphanTenantHome.tsx` | `tenant_personal_maintenance_logs`, `add_tenant_personal_maintenance_atomic` | Existing atomic RPC retained; runtime not verified |
| Independent-to-managed linking | `/tenant/invitation` | Invitation route and independent tenant UI | tenant invitation/claim workflows | Route/link retained; end-to-end claim not run |

## Certification status definitions

- **Source observed:** Route/component/data flow found in supplied source.
- **Source updated:** Implementation changed in the working copy.
- **Runtime verified:** Not claimed unless executed against a working application and test backend.
- **Production verified:** Not claimed unless validated against the deployed production environment with authorization.

No feature in this matrix is marked runtime-verified or production-verified in this handover.


## Cross-portal navigation and session controls

| Portal | Shared shell | Persistent header sign-out | Back/Forward | Direct-entry Back fallback |
|---|---|---|---|---|
| Manager / submanager | `PortalDeskShell` | Wired through `useAuth().signOut` | Shared controls | Manager dashboard `/` |
| Agency | `PortalDeskShell` | Wired through `useAuth().signOut` | Shared controls | Agency dashboard |
| Landlord | `PortalDeskShell` | Wired through `useAuth().signOut` | Shared controls | Landlord dashboard |
| Tenant | `PortalDeskShell` | Wired through `useAuth().signOut` | Shared controls | Tenant dashboard |
| Webhost | `PortalDeskShell` | Wired through `useAuth().signOut` | Shared controls | Webhost dashboard |

These are source-level wiring checks only. Actual sign-out/session invalidation and browser history behavior still require authenticated browser tests.
