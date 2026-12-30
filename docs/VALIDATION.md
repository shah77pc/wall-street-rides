# Validation of the source preview

Scope: curated source-only preview assembled from the local engineering project. The original source checkout and runtime remain untouched.

- Archived 2026-12-28 original-project records: 52/52 backend tests; 22/22 rider; 11/11 driver; 6/6 courier; 14/14 admin/shared; 2/2 merchant; eight compiled web app targets. These records were not rerun for every Flutter target after sanitization.
- Dart SDK parser/formatter check on this stage: all 163 Dart files parsed with exit code 0 using `dart format --output=none`. Dependency-resolution warnings were expected because generated dependency directories were not copied. This is syntax validation, not an analyzer or build pass.
- Backend staged test result: 52 passed in 59.62 seconds, with one Starlette TestClient dependency deprecation warning. Tests used isolated temporary SQLite fixtures, disabled live routing and test-only credentials. No original database or external services were touched.
- Four actual screenshots reviewed visually and verified as synthetic, with no live map tiles, customer records or credentials. Each PNG contained only IHDR, IDAT and IEND chunks; no EXIF, textual metadata or trailing bytes.
- Generated files, local databases, native scaffolding, unverified third-party artwork and runtime credentials were intentionally excluded.

The shared design golden test source remains available, but golden image baselines are omitted. Set FLUTTER_ROOT to an installed SDK if regenerating golden images; the preview does not claim that full visual-golden suite has passed. Run ordinary isolated tests without live providers. No native build, production security review, real payment service, real dispatch or public deployment is claimed.