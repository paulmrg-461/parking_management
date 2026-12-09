import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../auth/domain/entities/user.dart';
import '../application/effective_role_cubit.dart';

/// Role gates for widgets: whether the signed-in user administers the ACTIVE
/// lot (platform admins: every lot). Without an [EffectiveRoleCubit] in the
/// tree the answer is the least privilege (false).
extension LotRoleContext on BuildContext {
  /// Rebuilds the caller when a lot switch changes the role.
  bool watchLotAdmin() {
    try {
      return select<EffectiveRoleCubit, bool>(
        (cubit) => cubit.state == UserRole.admin,
      );
    } on ProviderNotFoundException {
      return false;
    }
  }

  /// One-off read for callbacks (no rebuild), from the live states.
  bool readLotAdmin() {
    try {
      return read<EffectiveRoleCubit>().resolve() == UserRole.admin;
    } on ProviderNotFoundException {
      return false;
    }
  }
}
