# Rules for the coding agent

## Before coding
Read PRD.md, TRD.md, DESIGN.md, TASKS.md and DECISIONS.md. For Claude Code, copy this file to CLAUDE.md.

## Working rules
- Work on one phase of TASKS.md at a time. Stop after it and report.
- Give a short plan before changing code.
- Check current official docs before using a package or API. Do not guess method names.
- If a document is wrong, impossible or contradictory, say so and ask. Do not silently change scope.
- Record each real decision in DECISIONS.md with date and reason.
- Small commits. Run `flutter analyze` and `flutter test` before saying done.
- Say clearly what you tested and what you did not.

## Code
- Feature-first folders: `lib/features/{trips,planner,pack,travel,share}`, `lib/core/{db,sync,api,theme}`
- UI reads from Drift through repositories, never directly from the network.
- No secrets in code or git. Provide `.env.example`.
- Every screen handles loading, empty, error and offline.

## Never
- Bulk download OpenStreetMap standard tiles
- Exceed or work around any provider's limits or terms
- Store Google Places content or reviews
- Show AI-invented places or call any place "safe"
