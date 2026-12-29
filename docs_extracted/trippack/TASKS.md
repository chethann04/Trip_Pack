# TripPack: Build Plan

One phase at a time. A phase is done only when its check passes on a real Android phone.

## Phase 0: Prove offline maps (do this first)
- [ ] Flutter app with maplibre_gl and the OpenFreeMap style
- [ ] Re-read OpenFreeMap terms; set User-Agent and 4-request limit
- [ ] Download one small area with a button
- **Check:** airplane mode, force-close, reopen: map renders and pans. If not, stop and report.

## Phase 1: Local planner
- [ ] Theme from DESIGN.md, navigation
- [ ] Drift schema, repositories
- [ ] Trips and stops: create, edit, delete, reorder, long-press add
- [ ] Timeline calculation with tests
- **Check:** all of it works with no network.

## Phase 2: Online planning
- [ ] Supabase project, anonymous auth, tables, RLS
- [ ] `search` and `route` Edge Functions
- [ ] Route line, distance, time; weather per stop
- **Check:** plan a 2-day trip with 6 stops; totals are correct.

## Phase 3: Trip pack and trip mode
- [ ] Area builder and tile estimator with tests
- [ ] Download screen, progress, retry, status chips
- [ ] GPS dot, next stop, directions, visited, skip
- [ ] Outdated route detection
- **Check:** real outdoor trip in airplane mode (GPS still works).

## Phase 4: Group
- [ ] Invite code, outbox sync, conflict tests
- **Check:** two phones, one offline, both converge after reconnecting.

## Phase 5: Smart features
- [ ] Nearby places
- [ ] AI suggestions with rain cautions
- [ ] "See reviews in Google Maps" button
- **Check:** every AI suggestion maps to a real candidate place.

## Phase 6: Beta
- [ ] Attribution screen, privacy note, crash reporting
- [ ] APK to five friend groups; collect feedback
