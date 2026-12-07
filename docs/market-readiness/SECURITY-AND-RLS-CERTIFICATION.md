# Security and RLS Certification

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


| Area | Verified | Status |
|---|---|---|
| Authentication boundaries | Webhost server-side role re-check; route guards (unit) | PASS (source) |
| Authorization in RPCs | 209 SECURITY DEFINER functions executable by `anon` (platform default); 16 are trigger functions, **177** reference caller identity, and the 16 remaining non-trigger exceptions were reviewed: token-based public flows (invitations, payment share links, public site config) plus low-risk lookups; `transfer_tenant_atomic` delegates to an authenticated-only function (anon EXECUTE now revoked) | PASS (local) |
| RLS enabled | 236/236 tables (migration-built schema) | PASS (local) |
| Anon-reachable policies not tied to caller | 14 found; 9 intentional public catalog reads; `tenant_self_registers` exploitable → **fixed**; orphan-claim UPDATE probed: unrelated approved manager cannot see/modify (0 rows) | PASS after fix |
| Cross-tenant/manager isolation | SQL tests (above) | PASS (local) |
| Secret scanning (tree) | Patterns for JWT, Stripe/Paystack, AWS, GitHub, Slack, Resend, sb_secret, private keys | No live secrets; k8s secrets are placeholders; M-Pesa sandbox passkey is Safaricom's public value |
| Secret scanning (history, 579 commits) | Same patterns | Only one `anon` JWT (old project `aelzsqxl…`), public by design |
| Published credentials | See F1 | Redacted; guard test added; **rotation BLOCKED** |
| Live RLS / advisors | — | BLOCKED |

Regression tests added: `edgeFunctionConfigCoverage.test.ts`, `publishedCredentialGuard.test.ts`, `callbackIpAllowList.test.ts` (spoof cases), `supabase/tests/rls/anon_tenant_write_lockdown.sql`.
