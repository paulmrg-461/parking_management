# UI-14: Reactive "unsaved changes" indicator in the settings save bar

Priority P2 | Size M | Depends on: ARC-10 (easier after the controllers holder) | Status: todo

## Goal
The save bar shows when the form differs from the saved settings, updating as
the operator types.

## Context
`lib/features/settings/presentation/widgets/settings_save_bar.dart` has no
dirty indicator; the page has a leave-confirm but it is not reactive because
no listener watches the field controllers. Around settings_page.dart line ~240
there is a snapshot list of current values (used by leave-confirm).

## Scope
Touch: `settings_page.dart` (or `SettingsControllers`), `settings_save_bar.dart`,
l10n (`settingsUnsavedChanges`), tests.

## Steps
1. Test first: typing in a field shows the indicator; reverting to the saved
   value hides it; after save it hides.
2. Build a `Listenable.merge` of all controllers (+ toggles through a
   `ValueNotifier<bool>`), and a `ValueNotifier<bool> dirty` computed by
   comparing the snapshot list to the saved one.
3. Pass `dirty` to `SettingsSaveBar`; show a small `StatusChip`/text
   ("Cambios sin guardar") with a semantics label.
4. Reuse the same dirty source for the leave-confirm.

## Acceptance criteria
- [ ] Indicator reacts per keystroke; hidden when clean.
- [ ] Leave-confirm unchanged in behavior.

## Tests to add
Widget tests (step 1) in `test/features/settings`.

## Commands to verify
```bash
flutter gen-l10n
flutter analyze
flutter test test/features/settings
```

## Pitfalls
- Dispose listeners. Do not rebuild the whole form on each keystroke: use
  `ValueListenableBuilder` around the bar only.
