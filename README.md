# Kwikkit

Kwikkit is a local-first toolbox for everyday digital tasks. Image processing,
PDF utilities, word counting, and QR generation run on-device. Before processing,
the app shows selected file details and settings; generated files are previewed
before the user saves or downloads them.

## PDF tools

- Merge, split, and rotate PDFs; export PDF pages as PNG images.
- Convert PDFs with selectable text to DOCX. This text-first conversion does
  not preserve the original layout, images, or scanned text; OCR is not included.
- Convert DOCX to PDF. Embedded images and complex Word layout may be omitted.
- Draw and place a visible signature on a selected PDF page. The signed copy
  keeps the original page content and embeds the signature image; it is not a
  certificate-based digital signature. Signing is available in the installed
  mobile or desktop app, not the web version.
- Compress PDFs by rasterizing pages. This creates a smaller, image-based copy
  when the selected settings reduce size, but removes selectable text, links,
  and vector content. The original is left untouched.

All document processing stays on-device. No document conversion API keys or
uploads are used.

## Developer & code viewers

- JSON files are validated and formatted; CSV files are shown as a paged table.
- Markdown opens as a formatted, selectable preview, with a source view.
- HTML opens as a static page preview, with a source view. Scripts, forms,
  frames, images, remote assets, and non-local links are omitted; inline styles
  are retained where safe.
- Text viewers accept files up to 20 MB and never modify or upload the source.

## Local data

- Favorites and recent tools use `shared_preferences`.
- Native finished files are stored under the app's documents directory in
  `Useful/outputs`. On web, results download through the browser; the in-app
  recent-results list lasts for the current page session.
- My files can preview images, the first PDF page, and DOCX text, and list ZIP
  contents. Web results can be downloaded again; native files can be shared or
  opened through the platform share sheet.
- Source files are not changed or uploaded by these tools.
- Keychain-backed secure storage is not included because this version has no
  credentials or secrets to store.

## Run

```sh
flutter pub get
flutter run
```
