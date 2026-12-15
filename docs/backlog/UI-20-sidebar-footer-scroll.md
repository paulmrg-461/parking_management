# UI-20: Sidebar footer scrolls on very short desktop windows

Priority P3 | Size S | Depends on: none | Status: todo

## Goal
On short desktop windows the sidebar footer (user, theme, site, logout) stays
reachable.

## Context
UX audit: "Footer grows on very short desktop windows (not scrollable)".
Files: `lib/app/shell/sidebar/sidebar_footer.dart`, `app_sidebar.dart`
(~426 lines).

## Scope
Touch: those two files + a widget test.

## Steps
1. Test first: pump the sidebar at 1100x420 and assert no overflow exception
   and that the logout control can be scrolled into view.
2. Make the navigation list `Expanded` + scrollable and keep the footer fixed
   but compact; if still too tall, make the middle + footer one
   `CustomScrollView` with the footer in a `SliverFillRemaining(hasScrollBody:
   false)`.
3. Verify the collapsed (84 dp) sidebar too.

## Acceptance criteria
- [ ] No overflow at 1100x420; tooltips still present in collapsed mode.

## Tests to add
Overflow test (step 1).

## Commands to verify
```bash
flutter analyze
flutter test test/app
```

## Pitfalls
- Keep >= 48 dp targets and the primary dot on a closed active section.
