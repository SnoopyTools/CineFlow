# CineFlow v0.14

Native SwiftUI media library prototype for iOS 16+. No advertising or tracking SDKs. Browse your personal media, authorised HTTPS video streams and compatible catalogues. Includes poster cache, movies and TV tabs, search, watchlist and resume playback.

## Build
Run the Build unsigned IPA workflow under GitHub Actions. The workflow runs the portable Swift regression tests, generates an Xcode project with XcodeGen, compiles for iPhone and packages an unsigned IPA. Signing is required for installation.

## Catalogue
Home > Connect catalogue supports authorised HTTPS JSON catalogues, GET and POST requests, dot-separated response paths and optional mapping. The RoChoice diagnostic route selector does not constitute a working live integration. Authentication, parameters, schemas and live playback remain unverified. Use only endpoints and media you are authorised to access. Offline sample titles use placeholder URLs and are not playable.

v0.9 supports metadata-only titles and episodes, numerical or string provider IDs, and stable local IDs. No automatic playback URL discovery or detail requests. The original IPA and analysis files are not included.

## RoChoice metadata parser (experimental)
Field names were independently extracted from the IPA configuration. Enable the RoChoice metadata toggle in Connect catalogue, choose the appropriate movie or TV category, and fetch an authorised response or paste a sample. The parser accepts an array of vod_id/vod_name objects or a single nested vod_list, and maps artwork, year, description and genre. Category IDs, live response envelopes, request methods, authentication and playback are not verified. The tests use synthetic fixtures; no live service compatibility is claimed.

## Automatic catalogue refresh
Connect catalogue > enter an authorised request contract > Connect and enable automatic refresh. A successful request saves its configuration locally; subsequent launches and pull-to-refresh fetch the saved catalogue, showing progress and errors while retaining existing titles. Use only non-secret request parameters; this prototype does not store credentials securely. No default live provider request is assumed; RoChoice's request contract remains unverified.

## Default API startup test
Without a saved catalogue, launch now attempts the original public initialisation and channel-list endpoints using experimental unauthenticated GET requests. Home shows HTTP status, JSON shape or network error; no response values or credentials are displayed. An access refusal stops the test. If the channel response contains a recognised public metadata list, titles appear on Home; unknown categories remain Unclassified. No live request contract or playback integration is claimed. Disable the startup test with the Home toggle. Existing saved catalogue profiles still take precedence.

## v0.13 response diagnosis
Device testing of v0.12 confirmed HTTP 200 at both startup endpoints, but neither body parsed as JSON. The app now reports MIME type, byte count and body classification without displaying response values. The Home screen can copy the report. The request contract and live catalogue remain unverified.

## v0.14 transport correction
A device network capture established that the original app uses signed authenticated POST requests and opaque Base64-like response bodies. CineFlow now supports standard multipart text fields and plain Base64-wrapped JSON for authorised compatible catalogues. It does not include captured credentials, signing secrets, or a proprietary decryption implementation. The original startup GET is no longer issued automatically without a configured catalogue. An authorised authentication and response contract is still required for live original provider integration.

## v0.15 metadata support
Optional cast, director, region, score, series progress, reported episode total and raw category identifiers are retained for compatible catalogue responses. These field names occur in the original packaged configuration; their exact live schema and semantics are not verified. No category or playback URL is inferred. Older libraries remain supported. Tests use synthetic content and no original provider credentials. Original API authentication and encrypted response handling remain unresolved.
