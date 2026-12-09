/// A side effect of an auth transition, wired by the composition root.
typedef AuthHook = Future<void> Function();

/// Cross-feature work tied to the session lifecycle, injected into
/// `AuthCubit` so the auth feature does not depend on sync, push or lots.
///
/// Hooks are maps so a failure is logged with its step name; insertion order
/// is the execution order.
class AuthHooks {
  const AuthHooks({
    this.sessionReady,
    this.signedIn = const {},
    this.signingOut = const {},
    this.pendingWork,
  });

  /// Awaited BEFORE the session is exposed (selects the active lot so the
  /// first request already carries `x-lot-id`).
  final AuthHook? sessionReady;

  /// Run in the background after login AND after a cold-start restore
  /// (outbox flush, push registration, branding).
  final Map<String, AuthHook> signedIn;

  /// Run before the session is dropped, while the token still works (push
  /// unregister). Each is bounded by `AuthCubit.signingOutTimeout`.
  final Map<String, AuthHook> signingOut;

  /// Pending offline mutations of the signed-in user.
  final Future<int> Function()? pendingWork;
}
