# SEC-08: `phase` (entry/exit) in the public evidence response

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
The public evidence page can group photos by entry and exit.

## Context
`evidence_photos.phase` ('entry' | 'exit', default 'entry') exists since
`0127_damage_comparison.sql`, and the operator sheet already groups by it. The
public payload does not carry it: `EvidenceMedia`
(`lib/features/evidence/domain/entities/public_evidence.dart`) has `url`,
`takenAt`, `durationSeconds` only; the `public-evidence` Edge Function
(`supabase/volumes/functions/public-evidence/index.ts`, items built near line
~213 with `taken_at`) signs media and returns them. Videos have no phase
(entry only?): check the table.

## Scope
Touch: the SQL source that lists media for the function (find with
`grep -rn "evidence_photos" supabase/migrations/0148*.sql supabase/migrations/01*.sql`
and the function code), the Edge Function, `EvidenceMedia`, the public
evidence page widgets, l10n, tests.

## Steps
1. Find where the Edge Function reads media rows; add `phase` to the select.
2. Deno test first (`request_test.ts` or a new handler test): response items
   include `phase`; unknown/missing phase defaults to `entry`.
3. Add `phase` to `EvidenceMedia` (enum `EvidencePhase { entry, exit }`,
   tolerant parsing: default entry) with a test in the entity test file.
4. Group tiles under two section headers ("Entrada", "Salida") when both
   exist; a single group shows no header. Keep tile semantics
   ("Foto N de M, tomada ...").
5. l10n keys `publicEvidenceEntry`, `publicEvidenceExit` (es + en).

## Acceptance criteria
- [ ] Old clients ignore the extra field (additive JSON).
- [ ] Page shows grouped sections with entry/exit data; one group stays flat.

## Tests to add
Deno handler test, entity parsing test, widget test for grouping.

## Commands to verify
```bash
deno test --allow-env --allow-read supabase/volumes/functions/public-evidence
flutter gen-l10n
flutter analyze
flutter test test/features/evidence
```

## Pitfalls
- If a SQL function must change, follow the migration rules (latest body,
  explicit grants).
- Never expose storage paths; only signed URLs.
