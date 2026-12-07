# Runtime and Dependency Report

- Timestamp: 2026-12-07T03:37:15.457138+00:00
- Node: `v22.16.0`
- npm: `10.9.2`
- Locked dependencies require newer runtimes: `jsdom@30.0.1` requires Node `^22.22.2 || ^24.15.0 || >=26.0.0`; `undici@8.12.3` requires Node `>=22.19.0`.
- `npm ci --no-audit --no-fund`: attempted; did not complete within 300 seconds.
- Partial `node_modules` was removed after the incomplete install to avoid packaging an inconsistent dependency tree.
- A typecheck attempted against incomplete dependencies failed with missing type definitions; it is not a valid code verdict.
- Lint, Vitest and Vite commands could not run because their executables were unavailable after dependency installation failed.

Result: `BLOCKED`. Obtain a compatible Node runtime and complete a clean `npm ci` before interpreting application-level test results.
