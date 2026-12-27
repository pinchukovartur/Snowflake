# snowflake

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Snowflake geometry and Android releases

Use Flutter 3.50.4 and JDK 21 for this Android build. Android Lint needs
Java 21 when checking the billing plugin. Set up release signing in the
ignored `android/key.properties` before building a Play bundle.

After changing SVG templates in `assets/flakes/` or the cut generator,
regenerate the geometry and commit `assets/flakes.bin` with the edits.
The game loads these cuts directly at startup. The geometry test compares
each preset and each numbered stage against its source.

```sh
flutter pub get
flutter test tools/bake_flakes.dart
flutter test
flutter build appbundle --release
```
