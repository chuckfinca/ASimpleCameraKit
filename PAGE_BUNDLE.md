# Page bundle, version 1

A page bundle holds photos of a printed document's pages, in reading order. It is
what `PageCaptureSession.writeBundle(to:)` writes and what `PageBundle(contentsOf:)`
reads. Other programs may read and write it too, so this file is the contract.

## Layout

```
<name>.pagebundle/          a directory
  manifest.json
  page-001.jpg
  page-002.jpg
  …
```

- Page files are named `page-NNN.jpg`, numbered from 001 in reading order. Past 999 the
  number gets longer (`page-1000.jpg`). Readers must take names from the manifest,
  not from the directory listing.
- Nothing else in the directory has a meaning. Readers ignore unknown files.

## manifest.json

```json
{
  "version": 1,
  "created": "2026-12-16T09:30:00Z",
  "title": "Minuet in G",
  "pages": [
    {"file": "page-001.jpg", "source": "camera", "perspectiveCorrected": true},
    {"file": "page-002.jpg", "source": "photos", "perspectiveCorrected": false}
  ]
}
```

| Key | Type | Meaning |
|---|---|---|
| `version` | integer | Always `1` for this format. A reader rejects any other value. |
| `created` | string | When the bundle was written, ISO 8601 in UTC (`2026-12-16T09:30:00Z`). Readers also accept fractional seconds (`…09:30:00.250Z`). |
| `title` | string or `null` | A name the user gave. Always present; `null` when there is none. |
| `pages` | array | The pages **in reading order**. May be empty only if a writer has no pages; the kit never writes an empty bundle. |
| `pages[].file` | string | A plain file name inside the bundle: no `/`, `\`, `.` or `..`. |
| `pages[].source` | string | Where the photo came from: `"camera"`, `"photos"` (the photo library) or `"files"` (an image file). |
| `pages[].perspectiveCorrected` | boolean | `true` if the page was found in the photo, cut out and squared up; `false` if the image is the whole photo, only turned upright. |

Keys may come in any order. The kit writes them sorted and pretty-printed.

## Page images

- **JPEG at quality 0.9, in sRGB** (the file carries the sRGB IEC61966-2.1 profile).
- **Upright in its pixels.** The photo's orientation is applied to the pixels before
  writing, and the file has no EXIF orientation tag. A reader can ignore orientation
  metadata entirely.
- **Full resolution.** Nothing is scaled down after capture. A camera page is as large as the
  photo the camera was asked for (`PageCaptureOptions`; by default about 12 MP, 4032 × 3024 on
  iPhones, and never under 3000 px on the long edge when the camera can do more). A straightened page
  is at least as large as the page's longest edges in the photo. A page from the photo
  library or Files keeps the size of the file it came from, which may be small.
- No other metadata is kept (no location, no camera details).

## Writing

The kit assembles a bundle in a hidden sibling directory and moves it into place, so a
reader watching the parent directory never sees a half-written bundle. It refuses to
write over an existing bundle.

## Changes

A change that an existing reader would misread gets a new `version`. Adding an optional
key does not.
