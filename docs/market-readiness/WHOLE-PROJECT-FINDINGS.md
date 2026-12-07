# Whole-Project Findings (verified this session)

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


| # | Severity | Finding | Evidence | Status |
|---|---|---|---|---|
| F1 | **Critical** | Working passwords for 3 personal accounts (manager, tenant, **platform admin/webhost**) and the shared demo password published in README/AGENTS/API docs of a **public** GitHub repo since 2026-06-08/09 | `git log -S` on remote history (17 commits) | Redacted in source; **rotation BLOCKED (owner)** |
| F2 | **Critical** | Live project has **no Edge Functions deployed** → payments, webhooks, notifications, invitations cannot work live | MCP `list_edge_functions` = [] | BLOCKED |
| F3 | High | 21 security migrations (051–070) exist only in the ZIP, not on GitHub, very likely not applied live (e.g. 065 null-guard in remove_platform_admin, 062 unapproved-manager writes, 063/064 privilege escalation, 053/054 tenant self-write) | migration-provenance.json | BLOCKED (approval + live access) |
| F4 | High | `sync_tenant_payment_details` writes non-existent `tenants` columns since 20260811000001 → `create_lease_atomic` and `create-tenant-account` fail at runtime on a migration-built schema | fresh replay + golden_path_atomic_lease.sql | **FIXED** (20261207000001; not applied live) |
| F5 | High | Anonymous callers could INSERT `tenants` rows (unrestricted `tenant_self_registers` policy + anon grant) | anon_tenant_write_lockdown.sql (fails before, passes after) | **FIXED** (20261207000002; not applied live) |
| F6 | Medium | M-Pesa callback IP allow-list trusted the first `X-Forwarded-For` hop (client-forgeable) | callbackIpAllowList.test.ts | **FIXED** |
| F7 | Medium | Public `health-check` returned raw internal errors and ran service-role metrics queries for anonymous callers | source review | **FIXED** |
| F8 | Medium | 4 functions not declared in config.toml (implicit exposure) | config scan | **FIXED** + regression test |
| F9 | Low | Non-constant-time service-key comparison in 6 functions | grep | **FIXED** |
| F10 | High | npm audit: 1 critical, 4 high, 17 moderate, 1 low | `npm audit --json` | 23 → 5 (1 high `tar` via @capacitor/cli dev tool; 4 moderate via vite-plugin-pwa build chain) |
| F11 | Medium | 2026-12-06 UI work broke typecheck (3), lint (12 errors), 25 unit tests | logs | typecheck/lint **PASS**; 15 tests fixed; 10 remain (identity decision) |
| F12 | Medium | 2026-12-06 palette fails WCAG AA contrast on public homepage (teal #0D9488 on white 3.74:1; #078D79 3.86–4.12:1; slate-400 2.56:1) | Playwright axe | FAIL – tied to identity decision |
| F13 | Medium | Migration renumbering (32a4caa, 2026-11-16) split duplicate version numbers (e.g. 20260903000031 had two files); manifest committed in the same commit doesn't match committed files for 7 migrations | modified-migrations-trace.json | Investigation complete locally; live reconciliation BLOCKED |
| F14 | Medium | Generated types cover 146/236 tables and 181/588 functions; 213 `as any` in non-test src (20 in payments/billing) | type-drift.json | NOT FIXED – regenerate from live schema (BLOCKED) |
| F15 | Info | All 422 RPC names called by app/Edge code exist in the migration-built schema | script output | PASS |
| F16 | Info | All 236 public tables have RLS enabled in the migration-built schema | catalog query | PASS (local) |

Prior-audit figures re-verified: 324 migrations, 8 manifest-changed, 166 not in manifest, 42 `verify_jwt=false`, 4 undeclared functions — all confirmed, now explained (see DATABASE-AND-MIGRATION-CERTIFICATION.md). The prior "116 destructive candidates" collapses to **3** real data-loss operations on statement-level inspection.
