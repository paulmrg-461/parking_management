# ARC-12: Move from Flutter beta to stable

Priority P3 | Size M | Depends on: stable SDK reaching the project's constraint | Status: blocked: waits for a stable release that satisfies the SDK constraint

## Goal
Production builds and CI use the stable Flutter channel.

## Context
`pubspec.yaml` pins `sdk: ^3.14.0-95.1.beta`; `.github/workflows/ci.yml` uses
`flutter-version: 3.51.0-0.1.pre` (twice, jobs `flutter` and the e2e job).
`flutter analyze` deprecation infos come from this pinned beta.

## Scope
Touch: `pubspec.yaml` (sdk constraint), `ci.yml` (both flutter-version lines
and channel), `docs/agent-memory.md`, `QUICKSTART.md`/docs that name the SDK.
Out of scope: dependency upgrades unrelated to the SDK.

## Steps
1. Check `flutter --version` on `stable`: is Dart >= the beta constraint's
   stable successor? If not, STOP (status stays blocked).
2. On a scratch branch: `flutter channel stable && flutter upgrade`, set the
   constraint to the stable Dart range, `flutter pub get`.
3. Fix breakages one by one (analyze, tests, web build, Android release).
4. Update CI to `channel: stable` and pin an explicit stable version.
5. Document the new version in `docs/agent-memory.md`.

## Acceptance criteria
- [ ] `flutter analyze`, `flutter test`, `flutter build web --release`,
      `flutter build apk --release` pass on stable.
- [ ] CI pins an exact stable version.

## Tests to add
None.

## Commands to verify
```bash
flutter --version
flutter pub get && flutter analyze && flutter test
flutter build web --release
```

## Pitfalls
- Do not switch the dev machine's channel without telling the human (it
  affects every project on it). Prefer a separate SDK checkout.
- NEVER `dart fix --apply`.
