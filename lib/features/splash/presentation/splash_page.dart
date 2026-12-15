import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/tokens.dart';

/// Branded first frame while the session restore (and lot memberships) runs.
/// The router keeps this route until `AuthCubit` resolves, so the app never
/// flashes the login form before deciding where to send the user.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = context.l10n;
    final dark = theme.brightness == Brightness.dark;
    final panel = dark ? scheme.primaryContainer : scheme.primary;
    final onPanel = dark ? scheme.onPrimaryContainer : scheme.onPrimary;
    final deep = Color.lerp(panel, scheme.scrim, dark ? 0.35 : 0.32)!;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [panel, deep],
          ),
        ),
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: -Space.xxl * 2,
                right: -Space.xxl,
                child: _Glow(color: onPanel, diameter: Space.xxl * 4),
              ),
              Positioned(
                bottom: -Space.xxl * 1.5,
                left: -Space.xl,
                child: _Glow(color: onPanel, diameter: Space.xxl * 3.5),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: Space.xxl * 2 + Space.sm,
                      height: Space.xxl * 2 + Space.sm,
                      padding: const EdgeInsets.all(Space.md),
                      decoration: BoxDecoration(
                        color: dark
                            ? scheme.surfaceContainerLow
                            : scheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(Radii.lg),
                        boxShadow: [
                          BoxShadow(
                            color: scheme.shadow.withValues(alpha: 0.18),
                            blurRadius: 28,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Image.asset('assets/branding/logo.png'),
                    ),
                    const SizedBox(height: Space.lg),
                    Text(
                      l10n.appTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: onPanel,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: Space.lg),
                    SizedBox(
                      width: Space.lg + Space.xs,
                      height: Space.lg + Space.xs,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: onPanel,
                        backgroundColor: onPanel.withValues(alpha: 0.25),
                        semanticsLabel: l10n.loading,
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      l10n.loading,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: onPanel.withValues(alpha: 0.88),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.diameter});

  final Color color;
  final double diameter;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.06),
      ),
    ),
  );
}
