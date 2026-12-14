# Content packs (远程增量内容更新)

The reader ships a few files that are content, not code. Today that is one file:
`foliate-bundle.js` (the AZW3/Foliate engine). Changing it does not need a new
signed build — publish it as an immutable version directory and the app picks it
up on the next book open.

## Hosting lay-out

```text
<base>/manifest.json
<base>/versions/<contentVersion>/<relative path…>
```

- `<base>` is set once in `vreader/SupportingFiles/Info.plist` →
  `ContentUpdateBaseURL` (must be `https`). Empty means "no source" and the
  version sheet says so instead of failing a request.
- `<contentVersion>` is `YYYYMMDD-N` and only moves forward. The client refuses
  a manifest that is not newer than the active content.
- A version directory is immutable: to change content, publish a new version.

## Publish order

1. Upload every file of the version directory to
   `<base>/versions/<contentVersion>/…`.
2. Only after all of them are served, replace `<base>/manifest.json`.

Replacing the manifest first would point clients at files that are not there
yet; the client would fail its hash check and keep the old content, but there is
no reason to make it retry.

## Manifest

```bash
python3 scripts/content_manifest.py <content-dir> \
  --version 20261214-1 \
  -o <content-dir>/manifest.json
```

`<content-dir>` is the directory that becomes
`<base>/versions/20261214-1/` — the relative paths in it are exactly the names
the app asks the bundle for. For vreader today:

```bash
mkdir -p dist && cp vreader/Services/Foliate/JS/foliate-bundle.js dist/
python3 scripts/content_manifest.py dist --version 20261214-1 -o dist/manifest.json
# then upload dist/* to <base>/versions/20261214-1/ and dist/manifest.json to <base>/
```

The output is:

```json
{
  "contentVersion": "20261214-1",
  "files": [{ "path": "foliate-bundle.js", "size": 333390, "sha256": "…64 hex…" }]
}
```

## What the client does

1. `GET <base>/manifest.json` (no redirects followed, no cookies).
2. Same version as active → "已是最新".
3. Version directory already on disk → verify **every** file's SHA-256, then
   activate. A directory that does not verify is not activated.
4. Otherwise download only what is missing or changed — a byte-identical file in
   another installed version is copied instead of downloaded
   (`ContentUpdateManager.donorURL`), and an interrupted run resumes from
   `staging/<version>`.
5. Verify the whole staging directory, move it to `versions/<version>`, write
   `state.json`. Only then is it active; readers already open keep what they
   loaded and the next open uses the new file.

## Rollback

Delete `state.json` from `Application Support/vreader-content/` — the reader
falls back to the shipped bundle on its next lookup. Removing the version
directory alone does not help while `state.json` still points at it.

## Non-goals

- The app binary itself (that still needs a signed install).
- Anything downloaded is data: the client never executes a downloaded binary,
  and only `foliate-bundle.js` is read as code by a WebView, with the same
  origin it always had.
