# UI-11: Exit-photo chips use `PhotoStrip`

Priority P2 | Size S | Depends on: none | Status: todo

## Goal
Exit evidence in check-out uses the shared `PhotoStrip` (thumbnails with a
48 dp remove target) instead of `Chip(onDeleted:)`.

## Context
`lib/features/check_out/presentation/widgets/exit_photos_section.dart` lines
~54-58 render `Chip(label: Text('${index + 1}'), onDeleted: ...)`; the delete
icon target is small. `lib/core/widgets/photo_strip.dart` (`PhotoStrip({photos:
List<Uint8List>, max, onAdd, onRemove(index)})`) already provides thumbnails,
an add tile and the limit notice (used by check-in).

## Scope
Touch: `exit_photos_section.dart` and its callers if the photo type is not
`Uint8List`, tests. Out of scope: angle guides (`AngleGuideBanner`,
`AngleSlotChips`) stay.

## Steps
1. Read `exit_photos_section.dart`; see what `photos` contains. If it holds
   file paths/XFile, load bytes in the owner (the page/cubit), not the widget.
2. Test first: removing photo N calls `onRemove(N)` through a >= 48 dp control;
   the add button key `damage_add_exit_photo` still exists (tests use it).
3. Replace the `Wrap` of chips and the add button with `PhotoStrip`
   (keep the key by wrapping or passing through; if impossible, update the
   tests that reference the key).
4. Keep the section title/hint/angle widgets.

## Acceptance criteria
- [ ] No `Chip(` in the file; remove target >= 48 dp (`androidTapTargetGuideline`).
- [ ] Add/remove still work; `maxPhotos` respected.

## Tests to add
Update `exit_photos_section` widget tests (add, remove, limit).

## Commands to verify
```bash
flutter analyze
flutter test test/features/check_out
```

## Pitfalls
- Do not change the evidence upload flow or ordering of photos.
