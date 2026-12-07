# Runtime and Dependency Certification

- Execution timestamp: 2026-12-07T03:45:34+00:00
- Node.js: `v22.16.0` (incompatible with the locked dependency requirements identified in the prior dependency inspection)
- npm: `10.9.2`
- Required runtime: Node 22.22.2+ for `jsdom@30.0.1` and Node 22.19.0+ for `undici@8.12.3`; use Node 22.22.2+ or a compatible supported Node 24 release.
- Attempted runtime acquisition: `curl -I -L --max-time 15 https://nodejs.org/dist/v22.22.2/`
- Result: BLOCKED — DNS resolution failed (`Could not resolve host: nodejs.org`).
- Clean dependency installation: NOT RUN in this execution because no compatible runtime could be installed and the previous incomplete `node_modules` tree had been removed.
- `node_modules` is absent from the working tree and final archive.

No lockfile or dependency engine constraints were weakened.
