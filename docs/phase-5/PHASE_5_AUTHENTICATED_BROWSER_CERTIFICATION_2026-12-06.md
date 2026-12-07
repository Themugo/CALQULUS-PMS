# Phase 5 — Authenticated Browser Certification

**Status: NOT RUN — BLOCKED BY RUNTIME AND TEST-ENVIRONMENT REQUIREMENTS**

The source archive includes Playwright configuration and 278 test/spec source files under `src/`, but the clean npm dependency installation timed out under Node v22.16.0. The locked `jsdom` and `undici` packages require a newer Node runtime. No authenticated staging URL, test accounts, database credentials or provider sandbox credentials were supplied in the execution environment.

Chromium is present in the host, but the project Playwright dependency/runtime was not installed and the application could not be started from a verified production build. Browser presence alone is not evidence of an executed browser journey.

| Portal | Login and authenticated journey | Cross-portal visibility/denial | Result |
|---|---|---|---|
| Agency | Not run | Not run | NOT CERTIFIED |
| Property Manager | Not run | Not run | NOT CERTIFIED |
| Landlord | Not run | Not run | NOT CERTIFIED |
| Tenant | Not run | Not run | NOT CERTIFIED |
| Platform Admin (`/webhost`) | Not run | Not run | NOT CERTIFIED |

## Required browser acceptance scenarios

The following seven journeys remain unexecuted: property onboarding; tenant onboarding; rent billing and sandbox collection; water billing; maintenance/work orders; financial statement/payout/reconciliation; and restricted Platform Admin operations.

## Responsive matrix

No browser viewport measurements or screenshots were captured. Required widths remain outstanding: 320, 360, 390, 430, 768, 1024, 1366 and 1440 CSS pixels.

## Required next evidence

Run Playwright against an isolated staging deployment with separate authenticated accounts for each portal. For every journey, record the UI action, API/server response, persisted test-database state, authorized portal visibility, negative authorization attempts and screenshot/trace. Run the full viewport matrix and accessibility checks. Do not mark a portal certified from a page-load smoke test alone.
