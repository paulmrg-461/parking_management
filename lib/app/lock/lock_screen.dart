import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/l10n/failure_messages.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../core/error/failure.dart';
import '../../features/auth/application/auth_cubit.dart';
import '../../features/auth/domain/entities/pin_check.dart';
import '../../features/auth/presentation/logout_guard.dart';

/// Full-screen PIN gate shown after the idle timeout.
///
/// The PIN is checked through [AuthCubit.verifyPin], which never emits an
/// auth state: the router keeps the current page underneath. Online it asks
/// the backend; offline it uses the salted verifier stored at the last
/// login. Only a WRONG PIN counts as an attempt: an unreachable backend
/// never burns the operator's attempts.
class LockScreen extends StatefulWidget {
  const LockScreen({
    super.key,
    required this.username,
    required this.onUnlocked,
  });

  final String username;
  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  static const _maxAttempts = 5;

  final _formKey = GlobalKey<FormState>();
  final _pin = TextEditingController();
  final _focus = FocusNode();
  bool _submitting = false;
  int _attempts = 0;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_submitting || !_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final auth = context.read<AuthCubit>();
    final check = await auth.verifyPin(_pin.text.trim());
    if (!mounted) {
      return;
    }
    if (check.status == PinCheckStatus.valid) {
      _pin.clear();
      widget.onUnlocked();
      return;
    }
    await _rejected(check);
  }

  Future<void> _rejected(PinCheck check) async {
    final wrong = check.status == PinCheckStatus.invalid;
    setState(() {
      _submitting = false;
      _attempts += wrong ? 1 : 0;
      _error = _message(check.failure);
    });
    _pin.clear();
    _focus.requestFocus();
    if (_attempts >= _maxAttempts) {
      await context.read<AuthCubit>().logout();
    }
  }

  String _message(Failure? failure) => failure == null
      ? context.l10n.lockWrongPin
      : context.l10n.failure(failure);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final remaining = (_maxAttempts - _attempts).clamp(0, _maxAttempts);
    return Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(scheme.surface, scheme.primaryContainer, 0.35)!,
              scheme.surface,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Radii.lg),
                    boxShadow: [
                      BoxShadow(
                        color: scheme.shadow.withValues(alpha: 0.1),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(Space.lg),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: Space.xxl + Space.lg,
                                height: Space.xxl + Space.lg,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(Radii.lg),
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      scheme.primaryContainer,
                                      Color.lerp(
                                        scheme.primaryContainer,
                                        scheme.secondaryContainer,
                                        0.6,
                                      )!,
                                    ],
                                  ),
                                  border: Border.all(
                                    color: scheme.primary.withValues(
                                      alpha: 0.14,
                                    ),
                                  ),
                                ),
                                child: Icon(
                                  Icons.lock_clock,
                                  size: Space.xl + Space.xs,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                            const SizedBox(height: Space.md),
                            Text(
                              l10n.lockTitle,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: Space.xs),
                            Text(
                              l10n.lockHint,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: Space.sm),
                            Center(
                              child: Chip(
                                avatar: const Icon(
                                  Icons.person_outline,
                                  size: 18,
                                ),
                                label: Text(widget.username),
                              ),
                            ),
                            const SizedBox(height: Space.md),
                            TextFormField(
                              key: const Key('lock_pin'),
                              controller: _pin,
                              focusNode: _focus,
                              autofocus: true,
                              obscureText: true,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(6),
                              ],
                              decoration: InputDecoration(
                                labelText: l10n.loginPin,
                                prefixIcon: const Icon(Icons.lock_outline),
                              ),
                              onFieldSubmitted: (_) => _unlock(),
                              validator: (value) =>
                                  (value ?? '').trim().length == 6
                                  ? null
                                  : l10n.pinInvalid,
                            ),
                            if (_error case final error?) ...[
                              const SizedBox(height: Space.sm),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  error,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: scheme.error),
                                ),
                              ),
                              Text(
                                l10n.lockAttemptsLeft(remaining),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            const SizedBox(height: Space.md),
                            ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: Layout.primaryAction,
                              ),
                              child: FilledButton.icon(
                                key: const Key('lock_unlock'),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(
                                    Layout.primaryAction,
                                  ),
                                ),
                                onPressed: _submitting ? null : _unlock,
                                icon: _submitting
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.lock_open),
                                label: Text(l10n.lockUnlock),
                              ),
                            ),
                            TextButton(
                              onPressed: _submitting
                                  ? null
                                  : () => confirmLogout(context),
                              child: Text(l10n.lockLogout),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
