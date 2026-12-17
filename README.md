# HOTWIRE

**A native iOS control app for MIATA.**

HOTWIRE is the companion interface for managing MIATA's AI infrastructure from a main iPhone while a spare device runs the gateway and agent infrastructure. The app includes connection and pairing, agent runs and timelines, provider/tool controls, mesh and cloud inventory, workspace and storage views, and desktop monitoring interfaces.

MIATA source and project overview: https://github.com/jaharcla/MIATA-community

## Source preview

This is a sanitized development snapshot from the local HOTWIRE source directory, which identifies itself as build 31. It is not a verified reconstruction of the signed build, a production release or a downloadable IPA. The public copy has not been rebuilt after sanitization. The private development repository and live installation remain separate.

- Swift 6 package targeting iOS 17 or later (`Package.swift`).
- SwiftUI application, connection, models, views, and test source.
- App assets and icons.

## Configuration and development

Before building, set `MIATAOrigin` in `Info.plist` to your own HTTPS MIATA gateway origin (scheme, hostname and optional port, without a path). The default is a deliberately nonfunctional example address. The public configuration does not contain the author's private endpoint or its transport exception. Configure your own app signing and bundle identifier if required. The `xtool.yml` is a starting point for the build configuration; no signing credentials or provisioning files are distributed. Use your own authorized MIATA pairing and credentials; do not commit them. Some features require compatible MIATA backend capabilities.

## Contributing

Architecture feedback, SwiftUI improvements, device testing, secure pairing and API compatibility work are welcome. Coordinate with the developer in https://github.com/jaharcla/MIATA-community/issues/1 or open an issue here. Do not post secrets or private endpoints.

A project-wide license has not yet been selected. Public visibility does not itself grant a general redistribution license; third-party materials retain their respective terms.