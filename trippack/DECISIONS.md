# Decision log

| Date | Decision | Why | Status |
|------|----------|-----|--------|
| 2026-12-29 | Offline-first; download and AI only online; plan, download, then travel | Founder's decision | Agreed |
| 2026-12-29 | Flutter, Android first | One codebase, fastest to test | Implemented |
| 2026-12-29 | MapLibre (`maplibre_gl 0.28.2`) + OpenFreeMap `liberty` style | Verified `setHttpHeaders` (User-Agent), `setOfflineMaxConcurrentRequests(4, 4)`, and `setOfflineTileCountLimit(2500)` exist in package source | Implemented, needs real-phone airplane-mode test |
| 2026-12-29 | Bundle Inter variable font (`assets/fonts/Inter.ttf`) | Works 100% offline with all weights | Implemented |
| 2026-12-29 | Android `minSdk = 23` | Compatible with MapLibre GL, Geolocator, and Supabase Flutter | Implemented |
| 2026-12-29 | No stored Google reviews; link out instead | Google terms restrict storage | Implemented |
| 2026-12-29 | No offline rerouting in MVP | Too complex for version 1 | Agreed |
