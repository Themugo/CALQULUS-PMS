# Source and Environment Baseline

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


## What was inspected / commands executed
| Item | Command | Result |
|---|---|---|
| Remote | `git clone --depth 1 https://github.com/Themugo/calqulus-pms` then `git fetch --depth=3000` | `main` @ `30b5ef3` (2026-11-30 20:02 +0300), 579 commits, public repo |
| Push access | `add_repo access=push` | **Refused** for this session → no push |
| ZIP vs remote | `diff -rq` | 107 files differ, 58 ZIP-only, 1 remote-only (`__pycache__`) |
| ZIP-only content | — | 21 migrations (`20260909000051…070`, `20261206000001`), portal UI rework, 15 Edge Function edits, tests, docs (2026-12-06 work never pushed) |
| Node / npm | `node -v; npm -v` | v22.23.5 / 10.9.9 |
| Locked engine floors | lockfile scan | jsdom `^22.22.2 \|\| ^24.15.0 \|\| >=26`; undici `>=22.19`; @napi-rs/lzma `^22.20` |
| Clean install | `npm ci --no-audit --no-fund` | **PASS** – 795 packages, 11 s, lockfile unchanged |
| `npm ls` | | exit 0 |
| Supabase config | `supabase/config.toml` | `project_id = hmgpltrjlsescfquqxeg` |
| Supabase account (MCP) | `list_projects` | Two projects: `CALQULUS PMS` (`hmgpltrjlsescfquqxeg`, eu-central-1, PG 17.6, created 2026-09-04) and an unrelated project. **No separate staging project and no branches.** |
| Live DB | `list_migrations`, `execute_sql select 1`, `get_advisors` | **BLOCKED** – connection timeouts; advisor API: "Project … is currently hibernated" |
| Live Edge Functions | `list_edge_functions` | **0 deployed** |

## Changes
* `package.json` engines → `node: ^22.22.2 || ^24.15.0 || >=26.0.0`, `npm: >=10.0.0`; `.nvmrc` = `22.23`; CI workflows pinned to `22.23` / `.nvmrc`.
* Git: remediation branch with the ZIP imported as one reviewable commit, then 5 remediation commits.

## Inventory (recounted)
27 feature modules · 1,134 src files · 296 test/spec files · 16 Playwright specs · 326 migrations (324 + 2 new) · 99 function dirs (98 with `index.ts`, `tests` has none) · 98 configured functions (was 94) · 43 `verify_jwt=false` (was 42; `accept-admin-invitation` added explicitly) · 107 scripts.

## Remaining risk / approval
* The only CALQULUS project visible may be production. Its environment designation is **not verified** (BLOCKED). No write was attempted.
