# UI/UX and Accessibility Audit

> **Session:** 2026-12-07 (Africa/Nairobi) · **Branch:** `remediation/market-readiness-20261207` (local; push not authorised for this session)
> **Base:** GitHub `Themugo/calqulus-pms` `main` @ `30b5ef3` + ZIP `CALQULUS-PMS-FULL-UPDATED-CERTIFICATION-BLOCKED-20261207-ACCESS-RECHECK` (imported as commit `587c413`)
> **Status vocabulary:** PASS = actually verified · FAIL = verified defect · BLOCKED = needs access/approval/external dependency · NOT TESTED · NOT APPLICABLE
> Evidence paths `evidence/…` are in this folder; `EVIDENCE-ZIP/…` are in the separate evidence archive.


## Fixed today
* Typecheck errors from 2026-12-06 work (hero promo alt text type; `replaceAll` under ES2020 lib).
* React lint errors: refs read during render in `PortalDeskShell` (now state); impure call in render path (`OrphanTenantHome`).
* **A11y:** tenant login `<h1>` read as "Your home.Your records.In one place." → whitespace restored between lines.
* Tenant home: balance uses `amount-display` (tabular, wraps on narrow screens); Pay Rent uses `var(--portal-accent)` instead of hard-coded Tailwind teal.

## Decision required — portal identity palette (blocks 10 unit tests + several E2E)
The 2026-12-06 session changed portal accents to Manager Garnet `#8B2342`, Landlord Premium Blue `#1769D2`, Agency Deep Navy `#102D4D`, Tenant Teal `#0D9488`, Platform Admin Purple `#7043B8`, and edited tests to match only partially. The brief for this session lists the CALQULUS identity as Navy `#0A2540` / Blue `#0074E6` / Cyan `#06B6D4` / Emerald `#10B981` / Lime `#84CC16`.

Evidence relevant to the decision (Playwright + axe, public homepage): serious **colour-contrast** failures — white on `#0D9488` 3.74:1, `#078D79` labels 3.86–4.12:1, `#94A3B8` mock text 2.56:1 (AA requires 4.5:1). 70 raw Tailwind palette classes (`teal-*`, `purple-*`…) remain in 7 shipped files.

| Remaining failing unit test | Cause |
|---|---|
| adminWebhostPhase8 | admin accent `#7043B8` vs expected `#123B5D` |
| calqulusBrandIdentity | public shell no longer uses `var(--calqulus-navy-900)` |
| landlordAuthShell (image) | background image changed |
| noDefaultPalette | 70 raw palette classes in 7 files |
| portalIdentityPropagation | login shell no longer uses `identity?.tagline` |
| portalNavigationPhase4 | 6 Dec test expects `/portal/inbox` in tenant mobile nav; code not updated |
| publicLanding ×3, unifiedPortalAccess | landing page markup duplicated / heading missing vs 6 Dec tests |

## E2E (system Chrome, `playwright.local-chrome.config` kept outside repo)
60 passed · 17 failed · 24 skipped. Failures: 1 real a11y (contrast, above); 13 stale copy assertions (headlines changed by redesign: "Welcome Back!" vs "Sign in", new hero copy); 3 mobile strict-locator collisions; 1 timeout (shell preview 390px). Status: **FAIL** until identity decided and specs updated.

## Not tested
Manual keyboard/screen-reader pass; 320/360/430px manual review; signed-in portal screens (no backend).
