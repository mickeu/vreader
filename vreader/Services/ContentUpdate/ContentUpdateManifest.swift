// Purpose: the remote content pack for vreader.
//
// The reader ships a few files that are really content, not code: the Foliate
// engine bundle is the one that changes between releases today. Reinstalling a
// signed IPA to change a 2 MB JavaScript file is a waste of a build slot, so
// those files can be published as an immutable version directory and picked up
// by the app on the next launch.
//
// Shape of a pack (served over HTTPS, one directory per version):
//
//   <base>/manifest.json
//   <base>/versions/<contentVersion>/<relative path…>
//
// `manifest.json` is replaced atomically and only after every file of that
// version is already uploaded. The client never trusts a URL from the manifest;
// every file is fetched from `<base>/versions/<contentVersion>/<path>` and its
// SHA-256 is checked against the manifest before it is used.

import Foundation

/// One published content version.
struct ContentUpdateManifest: Decodable, Sendable {
    let contentVersion: String
    let files: [ContentUpdateFile]
}

/// One file of a published content version.
struct ContentUpdateFile: Decodable, Sendable {
    /// Path relative to the version directory, e.g. `foliate-bundle.js`.
    let path: String
    /// Lowercase hex SHA-256 of the file's bytes.
    let sha256: String
    /// Size in bytes when the publisher knows it; used only for progress.
    let size: Int?
}
