# OPS-11: Kotlin / AGP warnings and firebase_core applying KGP

Priority P3 | Size M | Depends on: none | Status: todo

## Goal
Android builds are free of the Kotlin Gradle Plugin / AGP warnings, or each
remaining warning is documented with its owner and removal condition.

## Context
`android/settings.gradle.kts` declares `com.android.application` 9.1.1 and
`org.jetbrains.kotlin.android` 2.4.0 (a 2.4.10 variant was mentioned in the
review; verify the actual version in the file). AGP 9 has built-in Kotlin
support, so applying KGP separately and `firebase_core` applying KGP itself
produce warnings in `flutter build apk` output.

## Scope
Touch: `android/settings.gradle.kts`, `android/app/build.gradle.kts`,
`android/gradle.properties`, docs note. Out of scope: upgrading Flutter plugins
(ARC-12) or changing the application id.

## Steps
1. Capture the exact warnings: `cd android && ./gradlew :app:assembleDebug --warning-mode all 2>&1 | tee /tmp/gradle-warnings.txt`
   (do not run `clean`).
2. For each warning: classify as (a) ours (settings/build files), (b) a
   plugin's. Fix (a) per the AGP 9 migration guide
   (remove the explicit `org.jetbrains.kotlin.android` plugin if built-in
   Kotlin is on; check the guide text first, do not guess).
3. For (b) (e.g. `firebase_core`): note the plugin version and the upstream
   issue; pin a version only if a fixed one exists.
4. Rebuild debug and release to prove nothing broke.

## Acceptance criteria
- [ ] Warning list in your answer with a decision per item.
- [ ] Debug and release builds still succeed.

## Tests to add
None.

## Commands to verify
```bash
flutter pub get
flutter build apk --debug
```

## Pitfalls
- Do not bump AGP/Kotlin/Gradle versions "to see".
- Do not edit generated Flutter Gradle files.
