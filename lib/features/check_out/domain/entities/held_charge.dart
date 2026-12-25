import 'package:equatable/equatable.dart';

import 'submitted_charge.dart';

/// A charge that was sent and whose answer has not been seen, with what it
/// takes to ask for its receipt later. The buyer data and the exit photos are
/// not part of it: they are only sent after the payment.
class HeldCharge extends Equatable {
  const HeldCharge({
    required this.charge,
    required this.plate,
    required this.since,
    this.hadCustomer = false,
  });

  final SubmittedCharge charge;
  final String plate;

  /// First time it was sent; a retry with the same key does not renew it.
  final DateTime since;

  /// Buyer data was typed for its invoice and is not here.
  final bool hadCustomer;

  @override
  List<Object?> get props => [charge, plate, since, hadCustomer];
}
