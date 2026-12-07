# Phase 5 — Automated Test and Static Audit Results

**Runtime:** Node v22.16.0; npm 10.9.2.  
**Lockfile:** npm `package-lock.json`, lockfileVersion 3.  
**Test inventory:** 278 test/spec source files under `src/` (inventory count, not an executed test count).  
**Migrations:** 324 SQL files.

## Executed commands

| Command/check | Result | Evidence |
|---|---|---|
| Phase 4 source workflow check | PASS | 19/19 |
| Property/tenancy audit | PASS | 9/9 |
| Financial billing audit | PASS | `FINANCIAL_BILLING_OPERATIONS_AUDIT=PASS` |
| Billing due/payment routing audit | PASS | `BILLING_DUE_PAYMENT_ROUTING_AUDIT=PASS` |
| Cross-role source audit | PASS | `cross-role-isolation-audit: PASS` |
| Brand doctor | PASS | All four brand checks pass |
| Phase 3 portal source check | PASS | 12/12 |
| Final security source audit | PASS | 821 app source files; 324 migrations |
| Migration-chain structural audit | PASS | 324 migrations; 0 unexpected duplicate versions; 0 ordering warnings; live reconciliation required |
| Disaster recovery source audit | PASS | 116 destructive migration candidates identified |
| Operations readiness | PASS | Static repository audit |
| Edge reliability | PASS | 98 functions |
| Dependency provenance | PASS | Repository audit |
| Secret supply-chain scan | PASS | Repository audit |
| SBOM generation | PASS | 893 components generated from package-lock |
| SBOM audit | PASS | Lockfile SHA-256 matches; no duplicate PURLs |
| Runtime update policy | PASS | 89 direct dependencies |
| CI release gate | PASS | Repository-local checks; external vulnerability scan still required |
| Security regression matrix | EXTERNAL_REQUIRED | 0 failures; 1 external requirement |
| Migration integrity | FAIL | 8 modified hashes; 166 files absent from baseline manifest |
| Deployment drift | FAIL | Recorded package.json artifact hash/size mismatch; no Git checkout |
| Release readiness | BLOCKED | Evidence freshness policy unresolved; production/release evidence gate fails |
| Production release certification | FAIL | Deployment drift failure; 12 external requirements |
| Final production decision | BLOCKED_SECURITY_FAILURE | Two failures and 12 external requirements in generated decision |

## Runtime installation attempt

Command:

```bash
npm ci --ignore-scripts --no-audit --no-fund --prefer-offline
```

Result: timed out. The environment reports Node `v22.16.0`, while locked `jsdom@30.0.1` requires `^22.22.2 || ^24.15.0 || >=26.0.0` and `undici@8.12.3` requires `>=22.19.0`. npm cache was empty. The install did not complete; no test/build tool availability is inferred from the package manifest.

## Not executed

- `npm run typecheck`
- `npm run lint`
- `npm run test`, `npm run test:all`, `npm run test:critical`
- `npm run build`
- `npm audit --audit-level=high` / external SCA scan
- `npm run test:e2e` / Playwright journeys
- Database migration replay, live schema reconciliation and RLS tests
- Performance/load tests (`k6`)

These are marked NOT RUN/BLOCKED, not passed. No count of passed unit or integration tests is claimed.
