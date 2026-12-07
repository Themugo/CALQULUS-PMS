# Phase 5 — Deployment and Rollback Readiness Guide

**Current state: DO NOT DEPLOY — RELEASE GATES BLOCKED**

## Current blockers

- No clean Git checkout or bound release commit in the supplied archive.
- Existing deployment artifact manifest has a `package.json` hash/size mismatch.
- Migration integrity manifest does not reconcile with the candidate: 8 modified and 166 unmanifested migrations.
- No verified live migration history, staging deployment, database backup/PITR restore point or rollback execution evidence.
- No complete runtime test/build or authenticated browser certification.
- No production deployment was performed.

## Required pre-deployment sequence

1. Obtain the authoritative repository checkout and identify the exact release commit.
2. Compare all candidate files with that commit and generate a reviewed artifact manifest.
3. Reconcile all 324 migrations against the controlled database's migration history; resolve changed and unmanifested files without rewriting already-applied migrations.
4. Use Node.js 22.22.2 or another version satisfying every locked package engine requirement. Run `npm ci` from a clean checkout.
5. Run typecheck, lint, full automated tests, security/SCA scans and production build.
6. Validate migrations against a disposable database and execute live RLS/API/storage negative tests.
7. Run all five authenticated portal journeys and the seven business acceptance scenarios in staging.
8. Verify environment variables, Supabase project identity, storage, provider sandbox, notifications, logging, health checks and monitoring.
9. Obtain a verified backup/PITR restore point and execute a documented restore/rollback drill. Record operator, run IDs, timestamps and results.
10. Obtain required change approval and independent release attestation. Re-run all release gates against the immutable candidate artifact.

## Rollback principles

- Never reverse or edit already-applied financial or security migrations without a reviewed forward-fix/restore plan.
- Preserve transaction history and audit evidence.
- Stop promotion if schema drift, data-integrity mismatch or authorization regression is detected.
- Use a verified restore point and approved rollback procedure; do not assume a rollback script alone proves recovery.
- Validate application and database compatibility after rollback before reopening traffic.

## Explicit restriction

This guide documents readiness requirements only. It does not authorize deployment, production migrations, DNS changes, provider credential changes or production data modifications.
