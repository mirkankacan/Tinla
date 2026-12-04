# Tınla

A guitar and bağlama (saz) tuner for Android, built with Flutter.
Gitar ve bağlama için Android akort uygulaması.

> **Status: in development.** Nothing here is released yet. / Geliştirme aşamasında, henüz yayınlanmadı.

## What it does

Tınla listens through the microphone, works out which string you played and shows how many cents sharp or flat it is.

- Guitar: 11 tunings (Standard, Drop D, DADGAD, open tunings, ...).
- Bağlama: 10 tunings (called *düzen* in Turkish: Bozuk, Bağlama Düzeni, Misket, Müstezat, ...), for long-neck and short-neck instruments.
- Automatic string detection, with a manual lock by tapping a tuning peg.
- Free tier (Standard, Drop D, Half Step Down; Bozuk, Bağlama Düzeni) with a banner ad; a one-time Pro purchase (`tinla_pro`) unlocks every tuning and removes ads.

## Tech

Flutter 3.50 / Dart 3.14, Android only. Clean Architecture (`presentation → domain ← data`), checked by `test/architecture_test.dart`. Microphone input with `record`, pitch detection with YIN (`pitch_detector_dart`), state with Riverpod.

## Develop

```
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Application ID: `com.mirkankacan.tinla`. It cannot change after the first Play Store upload.

## Release checklist

Not automated; these need the owner's accounts.

1. **Signing key.** Create an upload keystore (`keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`), keep it out of git, and back it up with its passwords. Losing it blocks every future update. Wire it into `android/app/build.gradle.kts` through a git-ignored `key.properties`; release builds sign with the debug key until then.
2. **AdMob.** Create the app and a banner unit, then replace the Google test ids in `lib/data/config.dart` and the `APPLICATION_ID` meta-data in `AndroidManifest.xml` (both marked `shortcut:`).
3. **Play Console.** Create the app, the one-time product `tinla_pro`, the privacy policy, and the Data safety form (ads, advertising ID).
4. **Internal test.** `flutter build appbundle`, upload, add a license tester, then check: buy, cancel, pending, restore after reinstall, ads gone after Pro, offline start keeps Pro, consent form shown where required.

The bağlama tuning notes come from Karahan & Doğan, *Online Journal of Music Sciences* 2025, 10(3), 678–702. Entries that are not yet verified against their source are marked `UNVERIFIED` in the code.

Design references live in `docs/design/`.

## License

No license has been granted yet. All rights reserved for now. / Henüz bir lisans verilmedi, tüm haklar saklıdır.
