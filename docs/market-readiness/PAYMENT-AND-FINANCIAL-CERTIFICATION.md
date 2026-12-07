# Payment and Financial Certification

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


| Area | Evidence today | Status |
|---|---|---|
| Ledger posting & idempotent replay | `financial_integrity_payment_engine.sql` 8/8 on real schema (full payment closes invoice, replay is idempotent, partial/over-payment, allocation sums) | PASS (local) |
| Duplicate posting controls | Unique indexes: `payment_tx_checkout_id_unique`, `payment_transactions_callback_secret_uidx`, `payment_tx_ref_tenant_unique`, `payment_tx_idempotent_key_unique`; `FOR UPDATE` + advisory lock in `process_payment_atomic`; Paystack/Stripe event claim RPCs | PASS (source + SQL) |
| Client-reported success | No client writes to `payment_transactions`/`payments`/`payment_allocations`/`invoices` found | PASS (source) |
| Webhook trust | Signature or per-transaction secret before any side effect | PASS (source) |
| Lease → payment terms | Was broken (F4) → fixed | PASS after fix (local) |
| Billing / statements / reconciliation unit suites | Included in 2,166 passing unit tests (`src/test/financial-integrity`, `property-based`) — mocked clients | PASS (unit) |
| Provider sandbox (M-Pesa, Paystack, Stripe, bank) | — | BLOCKED (no credentials) |
| Live ledger correctness | — | BLOCKED |

Billing, payment, reconciliation and ledger are therefore **not certified for production**: logic verified locally; provider and live verification outstanding.
