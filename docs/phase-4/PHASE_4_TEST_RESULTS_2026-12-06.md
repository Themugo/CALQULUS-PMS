# Phase 4 — Test Results

## Environment

- Node.js: `v22.16.0`
- npm: `10.9.2`
- Lockfile: npm `package-lock.json`, lockfileVersion 3
- Locked `jsdom@30.0.1` engine: `^22.22.2 || ^24.15.0 || >=26.0.0`
- Locked `undici@8.12.3` engine: `>=22.19.0`
- `npm ci --ignore-scripts --no-audit --no-fund`: timed out; dependency installation incomplete.

## Executed checks

| Command | Result |
|---|---|
| Phase 3 archive ZIP integrity check | PASS |
| `npm run phase4:workflow-check` | PASS — 19/19 |
| `npm run audit:property-tenancy-operations` | PASS — 9/9 |
| `npm run audit:financial-billing-operations` | PASS |
| `npm run audit:billing-due-payment-routing` | PASS |
| `npm run audit:cross-role` | PASS |
| `npm run brand:doctor` | PASS |
| `npm run phase3:portal-check` | PASS — 12/12 |

## Not executed / blocked

- `npm run typecheck`: not run; incomplete dependency installation.
- `npm run lint`: not run; incomplete dependency installation.
- `npm test` / `npm run test:all`: not run; incomplete dependency installation.
- `npm run build`: not run; incomplete dependency installation.
- Playwright/browser/E2E: not run; no working installed browser/test toolchain and no authenticated staging session.
- Responsive viewport tests (320–1440px): not run.
- Live database migrations, RLS, JWT authorization and cross-tenant API tests: not run; no controlled DB session supplied.
- Payment/email/SMS/push sandbox delivery: not run.

Static checks are source-contract checks, not substitutes for executing the application's tests. Do not interpret test-file presence as a passing test.
