import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/l10n.dart';
import '../core/l10n/locale_cubit.dart';
import '../core/security/auto_lock_cubit.dart';
import '../core/network/connectivity_cubit.dart';
import '../core/sync/sync_status_cubit.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_cubit.dart';
import '../core/widgets/search_shortcuts.dart';
import '../features/auth/application/auth_cubit.dart';
import '../features/lots/application/effective_role_cubit.dart';
import '../features/lots/application/lots_cubit.dart';
import '../features/settings/application/branding_cubit.dart';
import 'router/app_router.dart';
import 'router/route_access.dart';
import 'lock/app_lock_gate.dart';
import 'router/go_router_refresh_stream.dart';

/// Root widget. Owns the router and its auth refresh listenable so both are
/// created once and disposed with the app (no global router singleton).
class ParkingApp extends StatefulWidget {
  const ParkingApp({
    super.key,
    required this.authCubit,
    required this.syncStatusCubit,
    required this.brandingCubit,
    required this.roleCubit,
    this.connectivityCubit,
    this.lotsCubit,
    this.themeCubit,
    this.localeCubit,
    this.autoLockCubit,
    this.initialLocation = homePath,
  });

  final AuthCubit authCubit;
  final SyncStatusCubit syncStatusCubit;
  final BrandingCubit brandingCubit;

  /// Role in the ACTIVE lot: drives the route guards and the shell.
  final EffectiveRoleCubit roleCubit;

  /// Multi-lot context; optional so single-lot tests can omit it.
  final LotsCubit? lotsCubit;

  /// Device appearance preference; optional so tests keep the system theme.
  final ThemeCubit? themeCubit;

  /// Device language preference; optional so tests stay on Spanish.
  final LocaleCubit? localeCubit;

  /// Idle-lock policy; optional so widget tests never get covered by it.
  final AutoLockCubit? autoLockCubit;

  /// Drives the offline banner; optional so tests can omit it.
  final ConnectivityCubit? connectivityCubit;

  /// Deep link captured before the bootstrap splash touched the browser
  /// history (web); home everywhere else.
  final String initialLocation;

  @override
  State<ParkingApp> createState() => _ParkingAppState();
}

class _ParkingAppState extends State<ParkingApp> {
  late final GoRouterRefreshStream _authRefresh;
  late final GoRouterRefreshStream _roleRefresh;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _authRefresh = GoRouterRefreshStream(widget.authCubit.stream);
    // A lot switch can turn an admin into an operator: re-run the redirect.
    _roleRefresh = GoRouterRefreshStream(widget.roleCubit.stream);
    _router = buildRouter(
      widget.authCubit,
      Listenable.merge([_authRefresh, _roleRefresh]),
      roles: widget.roleCubit,
      initialLocation: widget.initialLocation,
    );
    // Seed from Hive, then refresh: a no-network first run just stays put.
    unawaited(widget.brandingCubit.load());
    if (widget.lotsCubit case final lots?) {
      unawaited(lots.load());
    }
    widget.themeCubit?.restore();
    widget.localeCubit?.restore();
  }

  @override
  void dispose() {
    _router.dispose();
    _authRefresh.dispose();
    _roleRefresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: widget.authCubit),
        BlocProvider<SyncStatusCubit>.value(value: widget.syncStatusCubit),
        BlocProvider<BrandingCubit>.value(value: widget.brandingCubit),
        BlocProvider<EffectiveRoleCubit>.value(value: widget.roleCubit),
        if (widget.lotsCubit case final lots?)
          BlocProvider<LotsCubit>.value(value: lots),
        if (widget.connectivityCubit case final connectivity?)
          BlocProvider<ConnectivityCubit>.value(value: connectivity),
        if (widget.themeCubit case final theme?)
          BlocProvider<ThemeCubit>.value(value: theme),
        if (widget.localeCubit case final locale?)
          BlocProvider<LocaleCubit>.value(value: locale),
        if (widget.autoLockCubit case final lock?)
          BlocProvider<AutoLockCubit>.value(value: lock),
      ],
      child: SearchShortcuts(child: _withTheme(widget.themeCubit)),
    );
  }

  Widget _withTheme(ThemeCubit? cubit) {
    Widget app(ThemeMode mode) {
      final localeCubit = widget.localeCubit;
      return localeCubit == null
          ? _app(mode, defaultLocale)
          : BlocBuilder<LocaleCubit, Locale?>(
              bloc: localeCubit,
              builder: (context, locale) => _app(mode, locale),
            );
    }

    return cubit == null
        ? app(ThemeMode.system)
        : BlocBuilder<ThemeCubit, ThemeMode>(
            bloc: cubit,
            builder: (_, mode) => app(mode),
          );
  }

  Widget _app(ThemeMode mode, Locale? locale) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    onGenerateTitle: (context) =>
        context.read<BrandingCubit>().state.titleFor(context.l10n),
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: mode,
    locale: locale,
    builder: widget.autoLockCubit == null
        ? null
        : (context, child) => AppLockGate(
            cubit: widget.autoLockCubit!,
            child: child ?? const SizedBox.shrink(),
          ),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: _router,
  );
}
