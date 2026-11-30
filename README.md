# CineFlow v0.9

Native SwiftUI media library prototype for iOS 16+. No advertising or tracking SDKs. Browse your personal media, authorised HTTPS video streams and compatible catalogues. Includes poster cache, movies and TV tabs, search, watchlist and resume playback.

## Build
Run the Build unsigned IPA workflow under GitHub Actions. The workflow runs the portable Swift regression tests, generates an Xcode project with XcodeGen, compiles for iPhone and packages an unsigned IPA. Signing is required for installation.

## Catalogue
Home > Connect catalogue supports authorised HTTPS JSON catalogues, GET and POST requests, dot-separated response paths and optional mapping. The RoChoice diagnostic route selector does not constitute a working live integration. Authentication, parameters, schemas and live playback remain unverified. Use only endpoints and media you are authorised to access. Offline sample titles use placeholder URLs and are not playable.

v0.9 supports metadata-only titles and episodes, numerical or string provider IDs, and stable local IDs. No automatic playback URL discovery or detail requests. The original IPA and analysis files are not included.
