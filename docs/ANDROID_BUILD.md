# Android build and signing

## Package identity
Application ID: `com.maeentech.mindorbit`

## Debug APK
```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter build apk --debug
```

The debug APK is written to `build/app/outputs/flutter-apk/app-debug.apk`. It can be installed for internal testing and does not require a release signing identity.

## Signed release APK / AAB
A release update must use the same persistent signing key. Do not replace a key that has already been used for Play distribution.

Codemagic release workflows fetch the Android keystore reference `mind-orbit-release-key`. Upload the real keystore in Codemagic Code signing identities and use that exact reference name. The workflows stop if the keystore or any signing values are missing; they never silently generate a throwaway key.

## Gradle
The Android Gradle Plugin is pinned to 8.9.1 and Gradle to 8.11.1, the minimum Gradle release required by AGP 8.9. The committed launcher bootstraps this Gradle distribution on demand, so no wrapper JAR or generated signing material is committed.

## App icon and splash
The Android manifest uses the vector icon resource so the launcher remains available on the configured minimum Android API level. The adaptive-icon XML resources are also included for later refinement.
