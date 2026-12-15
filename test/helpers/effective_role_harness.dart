import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/lot/lot_context.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/features/auth/application/auth_cubit.dart';
import 'package:parking_management/features/lots/application/effective_role_cubit.dart';
import 'package:parking_management/features/lots/application/lots_cubit.dart';

import 'fake_key_value_store.dart';
import 'fake_lots_repository.dart';

/// Role in force for a page tested outside `ParkingApp`: the signed-in user
/// belongs to one lot with [lotRole] (default: their profile role) as the
/// membership role.
Future<EffectiveRoleCubit> effectiveRolesFor(
  AuthCubit auth, {
  String? lotRole,
}) async {
  final role =
      lotRole ??
      switch (auth.state) {
        AuthAuthenticated(:final session) => session.user.role.name,
        _ => 'operator',
      };
  final lots = LotsCubit(
    FakeLotsRepository([sampleLot(role: role)]),
    LotContext(FakeKeyValueStore(), LotSession()),
  );
  await lots.load();
  final roles = EffectiveRoleCubit(auth, lots);
  addTearDown(() async {
    await roles.close();
    await lots.close();
  });
  return roles;
}
