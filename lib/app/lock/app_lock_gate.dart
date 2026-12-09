import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/security/auto_lock_cubit.dart';
import '../../features/auth/application/auth_cubit.dart';
import 'lock_screen.dart';

/// Wraps the whole app: watches for idle time and covers the UI with
/// [LockScreen] while the session stays signed in. Any pointer interaction
/// resets the idle clock; the timer checks every 15 s and on resume, but only
/// while a session exists (the login screen never locks).
///
/// The username shown on the lock screen follows the CURRENT session: it is
/// refreshed on every transition to [AuthAuthenticated] and dropped on
/// sign-out, so the next user never sees (or types a PIN for) the previous
/// one.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.cubit, required this.child});

  final AutoLockCubit cubit;
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  Timer? _timer;
  String? _username;

  @override
  void initState() {
    super.initState();
    widget.cubit.restore();
    _username = _usernameOf(context.read<AuthCubit>().state);
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _check());
  }

  static String? _usernameOf(AuthState auth) =>
      auth is AuthAuthenticated ? auth.session.user.username : null;

  void _check() {
    if (_username != null) {
      widget.cubit.check();
    }
  }

  /// Sign-in (any user) starts a fresh idle period; sign-out releases the UI.
  void _onAuthChanged(BuildContext context, AuthState auth) {
    final username = _usernameOf(auth);
    if (auth is AuthAuthenticated || auth is AuthUnauthenticated) {
      setState(() => _username = username);
      widget.cubit.unlock();
    }
  }

  static bool _sessionChanged(AuthState previous, AuthState current) =>
      _usernameOf(previous) != _usernameOf(current) ||
      (current is AuthUnauthenticated && previous is! AuthUnauthenticated);

  @override
  void dispose() {
    _timer?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent && !widget.cubit.state) {
      widget.cubit.recordActivity();
    }
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _check();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthCubit, AuthState>(
      listenWhen: _sessionChanged,
      listener: _onAuthChanged,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) {
          if (!widget.cubit.state) {
            widget.cubit.recordActivity();
          }
        },
        child: BlocBuilder<AutoLockCubit, bool>(
          bloc: widget.cubit,
          builder: (context, locked) {
            final username = _username;
            if (!locked || username == null) {
              return widget.child;
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                widget.child,
                LockScreen(
                  key: ValueKey(username),
                  username: username,
                  onUnlocked: widget.cubit.unlock,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
