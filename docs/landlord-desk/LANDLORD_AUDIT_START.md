# Landlord audit - first pass (2026-11-30, scratch DB only)

Scope of this pass: database-side isolation only. Routes, screens and edge functions are NOT yet audited.

| Check | Result |
|---|---|
| Landlord RPCs (27 SECURITY DEFINER, granted to authenticated) | 24 reference `auth.uid()`; the other 3 are token-based invitation lookup, a boolean helper, and a landlord-list RPC (to review) |
| Policy tautologies (`x.col = x.col`) across all public policies | none left (the sub-manager one was fixed in 048) |
| Stranger (authenticated, no linked property) row visibility across 236 RLS tables | no table returns rows; 2 tables hit a 3s timeout and are unchecked |
| Landlord c1 vs another manager's rows (tables with manager_id) | only `maintenance_requests` has other-manager data in fixtures; c1 sees 0. Fixtures are too thin to prove more |
| SECURITY DEFINER functions without pinned search_path | 14 found; fixed in migration 050 (ALTER only) |

Open: build a second landlord + second manager fixture with invoices/payments/documents, then re-run the isolation sweep; audit landlord routes and edge functions; review `is_landlord_managed`, `get_webhost_landlords`.
