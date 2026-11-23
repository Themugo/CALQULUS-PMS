# Manager portal click-through checklist

Run after `npx supabase db push`, deploying functions, and `docs/engineering/DEMO_SEED_MANAGER.sql`.
Use the manager account. Tick each line; anything that fails goes in a note with the page and what you saw.

## Seed expectations (so you know the right numbers)
- 2 properties (Riverside Nairobi, Lakeview Kisumu), 6 units (2 vacant), 4 tenants, 4 invoices of KES 20,000.
- 1 invoice paid today by bank transfer; overdue by about 10, 45 and 100 days.
- With an owner linked: Riverside is collected by you at a 10% fee; Lakeview is collected by the owner at 8%.

## Command center
- [ ] Today strip: collected today 20,000; overdue 60,000; vacant units 2; waiting 0.
- [ ] With an owner linked: held for owners 18,000 and fee earned 2,000 on Riverside (Lakeview shows a fee due from the owner, not held money).
- [ ] Each tile opens its page (payments, overdue invoices, payouts, approvals, units).
- [ ] Quick actions: Record payment opens invoices; Send reminders asks to confirm and Cancel works; Add tenant opens the invite form.
- [ ] Collections tab: arrears ageing shows buckets for the 10, 45 and 100 day invoices; collapsed groups open and close.

## Owner payouts (needs an owner linked)
- [ ] Owner payouts page lists the owner with collected, fee, owed.
- [ ] Request more than owed: refused with the available amount. Request the owed amount: appears as pending.
- [ ] Request a payout for Lakeview: refused because the owner collects directly.
- [ ] Approve, then Mark paid with a reference; held for owners on the Today strip drops.

## Approvals
- [ ] Record a payment (Approvals > Outside payments): pick an overdue invoice, bank, with a reference. It appears pending and the invoice is unchanged.
- [ ] Accept it: invoice balance drops, a receipt is issued, Today collected rises.
- [ ] Reject another with a reason of under 5 characters: refused; with a proper reason: rejected.
- [ ] Waiver: as a sub-manager (with invoice permissions) request a write-off on an overdue invoice; as the manager approve it and see the balance fall. As the sub-manager, confirm you cannot approve.

## Pages
- [ ] Statements: owner statement pack for this month downloads CSV and prints; per-building statements still work.
- [ ] Statements, Contracts, Water Billing with the network blocked show an error with Retry.
- [ ] Back and Forward buttons work on every page you open; Settings and Sign out work.
- [ ] A sub-manager with only invoice permissions lands on the accountant home; one with only leases lands on leasing.
