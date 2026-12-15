import 'package:equatable/equatable.dart';

/// Server view of the lot's region (`lot_region_status`): whether the
/// currency can still change and why not. Only available online, to admins.
class RegionStatus extends Equatable {
  const RegionStatus({
    required this.country,
    required this.currency,
    this.currencyLocked = false,
    this.lockReasons = const [],
    this.fiscalEnabled = false,
  });

  final String country;
  final String currency;

  /// The lot already has amounts in its currency (see [lockReasons]).
  final bool currencyLocked;

  /// Kinds of rows that lock it: `sessions`, `shifts`, `passes`, `tariffs`,
  /// `pricing_rules`, `merchants`, `loyalty_rewards`.
  final List<String> lockReasons;

  /// Electronic invoicing is on: the lot cannot leave Colombia/COP.
  final bool fiscalEnabled;

  @override
  List<Object?> get props => [
    country,
    currency,
    currencyLocked,
    lockReasons,
    fiscalEnabled,
  ];
}
