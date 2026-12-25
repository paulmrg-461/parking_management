import 'package:equatable/equatable.dart';

enum TariffType { hourly, daily, nightly, monthly }

class Tariff extends Equatable {
  const Tariff({
    this.id,
    required this.categoryId,
    required this.type,
    required this.amount,
    this.startTime,
    this.endTime,
    this.active = true,
    this.version = 0,
  });

  final int? id;
  final int categoryId;
  final TariffType type;
  final int amount;
  final String? startTime;
  final String? endTime;
  final bool active;

  /// Row version from the server (`0` when unknown); offline edits send it so
  /// a concurrent change is a conflict, not an overwrite.
  final int version;

  @override
  List<Object?> get props => [
    id,
    categoryId,
    type,
    amount,
    startTime,
    endTime,
    active,
    version,
  ];
}

/// Ids of the active tariffs that no stay pays.
///
/// The server charges one per category and type: the active one with the lowest
/// id. A new price does nothing while the old tariff is still active. Monthly
/// ones are not part of a fare.
Set<int> tariffsNotCharged(Iterable<Tariff> tariffs) {
  final charged = <(int, TariffType), int>{};
  final active = [
    for (final tariff in tariffs)
      if (tariff.active && tariff.type != TariffType.monthly)
        if (tariff.id case final id?) (id: id, tariff: tariff),
  ]..sort((a, b) => a.id.compareTo(b.id));
  return {
    for (final (:id, :tariff) in active)
      if (charged.putIfAbsent((tariff.categoryId, tariff.type), () => id) != id)
        id,
  };
}
