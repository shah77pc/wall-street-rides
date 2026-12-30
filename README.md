# Wall Street Rides

I built Wall Street Rides as a locally runnable multi-application ride, delivery and commerce software prototype. The public source preview contains eight Flutter web role surfaces, a FastAPI / SQLite API, shared Dart design and map packages, and synthetic test fixtures. It is not an operational transport service, a production payment product or an Uber-affiliated platform.

## Engineering overview

| Area | Implementation |
| --- | --- |
| Rider | Ride search and booking, service launcher, trip and support views, business and delivery customer workflows |
| Driver | Availability, offer/dispatch lifecycle, trips, location and test earnings |
| Administration | Role-scoped operations, fleet and vehicle oversight, test ledgers and support |
| Dedicated portals | Fleet, finance, operations (dispatch/support), courier and merchant workspaces |
| API | FastAPI, SQLite persistence, validated requests, role-scoped access, simulated payment and commerce lifecycle |
| Shared packages | Dart geometry and schematic maps, reusable Flutter components, motion, accessibility and design tokens |

## Actual local demo screenshots

The images below are real browser captures from the fictional demo; the original role captures are retained for context. Phone-sized captures are responsive Flutter web views, not evidence of native Android/iOS builds. No real customer records or live navigation are shown.

**Rider V3: refined day and night service launcher**

I refined the rider experience with warm ivory and amber daytime surfaces, deep teal nighttime surfaces, and a more legible schematic map. The three V3 images below are actual 390 × 844 Chrome captures from my local Flutter web demo, running against a clean synthetic FastAPI/SQLite backend. They do not depict a native mobile app or live navigation.

![Rider V3 day home](docs/screenshots/rider-v3-day-home.png)

![Rider V3 night home](docs/screenshots/rider-v3-night-home.png)

**Rider V3: selected Premium after route estimates (synthetic fares; no ride requested)**

![Rider V3 selected Premium](docs/screenshots/rider-v3-premium-selected.png)

**Rider: service launcher (schematic map)**

![Rider service launcher](docs/screenshots/rider-services.png)

**Driver: synthetic dispatch offer (schematic map)**

![Driver demo offer](docs/screenshots/driver-demo-offer.png)

**Admin: local test-payments overview**

![Admin demo overview](docs/screenshots/admin-demo-overview.png)

**Merchant: demo store management**

![Merchant demo store](docs/screenshots/merchant-demo-store.png)

## Repository layout

- `apps/`: eight Flutter web application source trees
- `backend/`: FastAPI modules, contract documents and synthetic test suite
- `packages/ride_maps`: geometry, schematic maps and provider abstractions
- `packages/wall_street_design`: shared design components and licensed fonts
- `scripts/`: Windows local setup, build and loopback launch scripts
- `docs/`: project design/role documentation, validation limitations and real demo screenshots

## Run the offline demo

Prerequisites: PowerShell 7+, Python 3.13 recommended, Flutter 3.44+ and a supported desktop browser. Package setup can download dependencies from normal package registries. The app itself uses no live map provider in the supported demo flow.

```powershell
.\scripts\setup.ps1
$env:RIDE_DEMO_PASSWORD = Read-Host 'Choose a local demo password (12+ characters)' -MaskInput
.\scripts\run-backend.ps1 -Demo
```

In another terminal, from the root:

```powershell
.\scripts\run-app.ps1 rider -Device chrome -Demo
```

For additional role surfaces substitute `driver`, `admin`, `fleet`, `finance`, `operations`, `courier` or `merchant`. Or compile and serve all eight after setting your local demo password:

```powershell
.\scripts\start-platform.ps1 -Demo -Expanded -Build
```

Demo seed accounts are fictional `@example.test` identities (see [role scope](docs/ROLE_SCOPE.md)). They are created only in explicit demo mode. Supply your own local demo password; this stage contains no runtime default password, and demo buttons only fill a synthetic email address. Fixed passwords in test files are fixtures, never runtime credentials. The backend and bundled web server bind to 127.0.0.1 in the supported launchers. Start with an empty demo database; no real accounts, tokens, snapshots, test DBs or prebuilt bundles are distributed.

Native platform scaffolds and generated browser assets were omitted from this source preview. External provider wrapper code remains for context and tests, but Mapbox artwork/configuration is not bundled and the supported public launcher blocks Mapbox mode. The diagram maps are schematic and not suitable for navigation. Real maps would require separately authorized provider configuration and compliant attribution assets.

## Verification

- The original local project’s December 28, 2026 validation notes recorded 52 backend tests, 22 rider, 11 driver, 6 courier, 14 admin/shared and 2 merchant tests passing, plus eight Flutter web builds. These are historical original-project records, not a CI badge or a claim that the public preview was fully rebuilt.
- See [release notes](docs/VALIDATION.md) for checks actually performed on this sanitized preview. Flutter visual goldens and native builds are not included.
- Review [API](backend/API.md), [design](docs/DESIGN_SYSTEM.md), [role scope](docs/ROLE_SCOPE.md) and [payment limitations](backend/PAYMENTS.md) before evaluating the prototype.

## License and limitations

No project-wide open-source license has been chosen. The original code is publicly visible as a portfolio source preview; third-party fonts retain their respective SIL Open Font License 1.1 notices (see [third-party notices](THIRD_PARTY_NOTICES.md)). Dependency licenses remain with their packages.

All payments in this prototype are simulated, and all included demo accounts and data are fictional. Production readiness, accessibility audits, native device verification, security assessment, regulatory requirements, provider arrangements, real payment/identity integrations and operational support are outside this preview's verified scope. Do not expose demo services to the internet or use real personal/payment information.