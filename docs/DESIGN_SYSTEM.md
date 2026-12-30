# Wall Street ride platform design

The Flutter apps use the existing Bazaar Wall Street Flutter design package copied into `packages/wall_street_design` from the user's selected Bazaar package on the PC. The original package has not been edited. Existing generated token source is preserved, verified byte-identical by SHA-256.

## Ride brand: amber highlights

A central opt-in variant lives in `packages/wall_street_design/lib/ride_brand.dart`: `rideThemeData(Brightness.dark)` / `rideThemeData(Brightness.light)`. It derives the existing base theme and uses the existing amber/yellow palette:
- Amber fill and dark route: #FFC043 (yellow400)
- On-amber ink: black; standard primary controls retain the original white-on-dark / black-on-light style
- Light accent text and route: darker contrast-aware amber based on #7A5900 (yellow700)
- Focus, route and selected meaningful emphasis use the same semantic brand role
- Base black/gray surfaces, white content, semantic positive/negative/warning and informational roles remain intact.

All role apps call the shared ride theme, so the palette is controlled once. Do not invent new per-app brand colors. Use `context.ws` semantic roles, `WsType`, `WsSpace`, `WsRadius`, and existing Ws widgets first. New rider, driver and admin domain controls live in separate reusable files in the copied package, using the same surface, typography and interaction contracts.

Dark mode is the default. Desktop rider and dispatch workspaces use differentiated layered surfaces, map and operational panels; mobile layouts remain scrollable and accessible. Shared map uses high contrast schematic street hierarchy, explicit schematic notice and role-themed route/controls; it does not misrepresent offline schematic geography as real navigation. Real authorized maps are opt-in provider configurations.

## Verification

- Original base design tests remain intact in the copied package, except correcting two stale test-only empty-state baselines and late semantics-handle test disposal (original Bazaar untouched).
- Amber variant separately checks role preservation and text/focus/route contrast in both modes.
- Domain apps are independently analyzed and tested; final browser screenshots are in the ignored local `.runtime/browser-smoke` folder. Earlier light/basic screenshots are in `.runtime/browser-baseline`.
- Keep mobile and large-text widget tests in scope when adding any custom domain controls. Stock Material mechanisms may be used inside an adapted shared component for layout/focus/semantics, but no app should introduce default visibly styled Material controls or unrelated local color literals.

## Motion system

Every RidePlatform app uses shared `rideThemeData` route transitions, composed from the existing Wall Street `WsSharedAxisPageTransitionsBuilder`. The copied package adds `RideMotionPage`, `RideMotionPanel` and `RideMotionEntrance`, but does not invent a second timing palette. Use the existing `WsMotion` catalog for press, hover, entrance, expand, sheet, page, fade-through, shared-axis, number ticker, camera, glide and live indicators; every custom motion resolves against the current context so reduced-motion preferences apply. Stable identities on tab/page and status gates prevent four-second API polling from replaying entrances. Motion describes state changes, not decoration or artificial wait times. Maps avoid fetching tile intermediates during camera moves; current data and provider attribution remain visible.
