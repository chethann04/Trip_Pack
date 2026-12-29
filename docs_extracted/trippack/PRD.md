# TripPack: Product Requirements (PRD)

"TripPack" is a working name.

## 1. Problem
Friends travel to hills, forests, waterfalls and resorts where there is no network. The plan is scattered across chats and screenshots, and nobody can see the route or the next stop.

## 2. Product
An offline-first group trip planner. Plan together online, download a "trip pack", then run the whole trip with no network.

**Promise:** once a pack shows "Ready offline", the trip works in airplane mode.

## 3. Users
- **Organiser:** creates the trip, adds stops, shares the invite code.
- **Friend:** joins, suggests or edits stops, downloads the pack.

## 4. Flow
1. Plan (online): create trip, add places, order them by day.
2. Check (online): route, distance, time, weather, AI suggestions.
3. Finalise: the plan is marked ready.
4. Download (online): map areas, route, directions, timeline, place details, last weather forecast.
5. Travel (offline): map with GPS dot, next stop, mark visited, skip or reorder.
6. Reconnect: sync changes, recalculate route, offer map update.

## 5. MVP features

| ID | Feature | Done when |
|----|---------|-----------|
| F1 | Trips: create, edit, delete, dates | Works with no account and no network |
| F2 | Stops: search, long-press map, add, remove, reorder, move between days | Search is online; long-press works offline |
| F3 | Route: line, distance and drive time per leg and per day | Totals update after each online change |
| F4 | Timeline: start time plus visit duration gives arrival times | Recomputes offline using stored leg times |
| F5 | Weather per stop and date | Shows "as of <time>"; beyond forecast range says "Not available yet" |
| F6 | Trip pack download | Progress, size, retry; "Ready offline" only when every part is complete |
| F7 | Offline trip mode | Map, GPS dot, directions list, next stop, mark visited |
| F8 | Stale detection | Plan change after download shows "Route outdated" and an "Update" button |
| F9 | Share by invite code, group editing | Two phones see each other's changes after sync |

## 6. Phase 2
- F10 Nearby places (from OpenStreetMap) around a stay, for an unplanned next day
- F11 AI suggestions, including rain-friendly places
- F12 In-app ratings from our own users
- F13 "See reviews" button that opens Google Maps (online)

## 7. Later
Expense splitting, photo timeline, voice guidance, turn-by-turn with offline rerouting, iOS release.

## 8. Not in MVP
Live location sharing, bookings, chat, payments, offline search of all places, offline AI.

## 9. Important product rules
- Never show old weather or routes as current. Always label age or "outdated".
- Rain suggestions must carry a safety note. Waterfalls, streams and trek trails can be dangerous or closed in monsoon. The app says "check locally", never "safe".
- AI suggests only from real places returned by our search. It never invents a place.
- No Google reviews are copied or stored.

## 10. Success for the first test
Five friend groups each plan a real trip. At least four complete it using the app offline, with no blank-map moment on the planned route.

## 11. Open questions
- Final name
- College project, startup, or both (affects licences and hosting)
- Do friends need to edit, or only view?
