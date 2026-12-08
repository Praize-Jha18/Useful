# Useful

Useful is a local-first toolbox for everyday digital tasks. The first mobile
release includes image compression, image resizing, and image-to-PDF conversion.
Background removal, PDF compression, merging, and text utilities are shown as
coming soon rather than presented as working tools.

## Local data

- Favorites and recent tools use `shared_preferences`.
- Finished files are stored under the app's documents directory in
  `Useful/outputs`.
- Image processing runs on the device. Source files are not changed or uploaded.
- Keychain-backed secure storage is not included because this version has no
  credentials or secrets to store.

## Run

```sh
flutter pub get
flutter run
```
