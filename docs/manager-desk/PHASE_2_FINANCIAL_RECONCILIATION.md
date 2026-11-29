# Phase 2 — Financial Reconciliation

Scratch DB t11 (demo seed, period: month of 2026-11, Africa/Nairobi). Live figures UNKNOWN (live DB is empty / unverified).

| Item | Authoritative source | Notes |
|---|---|---|
| Expected rent | active leases `monthly_rent` (dashboard) | Not reconciled to invoices; a lease-based estimate |
| Billed | `invoices.amount` | |
| Amount received | `payment_transactions` status=completed, by `completed_at` | Includes partial payments; same source as the Today strip |
| Outstanding | `invoices.balance_due` for non-final statuses | Arrears RPC includes partially_paid |
| Partial payments | `payment_transactions.is_partial`, `allocated_amount` | |
| Overpayment | `credit_amount` | Returned by review RPC; not exercised (0 in test) |
| Refunds/reversals | `deposit_refunds` for deposits only | No rent reversal workflow was found feeding the totals; UNVERIFIED whether completed payments get reversed |
| Unallocated | `amount - allocated_amount` on completed rows | Not surfaced on dashboard; UNVERIFIED |

## Demonstrated discrepancy (scratch)
| Measure | Value |
|---|---|
| Invoices total (4 × 20,000) | 80,000 |
| Paid invoices (DEMO-1) | 20,000 |
| Completed payments (DEMO-1 20,000 + DEMO-2 partial 5,000) | 25,000 |
| DEMO-2 after partial | balance_due 15,000, partially_paid |
| Old dashboard collected rent | 20,000 |
| New dashboard collected rent | 25,000 |

The RPC could not be executed on the scratch DB (D1), so the old figure comes from the invoice-based formula in its source and from the fallback path.

## Fix decision
The discrepancy was fixed from existing records without a migration, in the client only (`fetchCashCollectedThisMonth`). It excludes failed/pending transactions and returns null on error, which keeps the invoice-based figure instead of showing zero. The period start uses `YYYY-MM-01` (UTC midnight), so there is a small edge-hour difference from the Nairobi-based Today strip. The RPC still returns the invoice-based `revenue_mtd`; aligning it needs a migration (see blockers).

## Not reconciled
Refund/reversal netting, unallocated cash, overpayment credit, landlord-collected vs agency-collected split on the dashboard, and ledger/GL totals. These are UNVERIFIED.
