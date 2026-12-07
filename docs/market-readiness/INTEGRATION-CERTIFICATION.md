# Integration Certification

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


| Integration | Implemented in source | Configured locally | Staging | Sandbox verified | Prod verified | Evidence |
|---|---|---|---|---|---|---|
| Supabase Auth/Postgres/PostgREST/Storage/RPC | Yes | Local PG16 replay only | No staging project exists | n/a | BLOCKED (hibernated) | replay + SQL tests |
| Edge Functions | Yes (98) | — | — | — | **0 deployed live** | MCP list |
| M-Pesa STK + callback + status | Yes | No | No | NOT TESTED | NOT TESTED | unit/contract tests (mocked) |
| Paystack checkout + webhook | Yes | No | No | NOT TESTED | NOT TESTED | unit |
| Stripe webhook | Yes | No | No | NOT TESTED | NOT TESTED | unit |
| Bank webhook | Yes | No | No | NOT TESTED | NOT TESTED | unit |
| Email (Resend) / SMS / WhatsApp / Push | Yes | No | No | NOT TESTED | NOT TESTED | unit |
| PDF / XLSX export | Yes | — | — | — | — | unit |
| Sentry | Config present | No DSN | — | — | NOT TESTED | — |
| PWA / service worker | Yes | Build generates `dist/sw.js` (26 precache entries) | — | — | — | build log |
| Capacitor | Config present | — | — | — | NOT TESTED | — |
| CI/CD (GitHub Actions) | Yes | Node pins updated | — | — | Not run (no push) | workflows |
| Terraform / Helm / k8s | Present | Placeholder secrets | — | — | NOT TESTED | — |

No integration is claimed live.
