import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parking_management/app/app.dart';
import 'package:parking_management/app/di/injection.dart';
import 'package:parking_management/core/network/connectivity_cubit.dart';
import 'package:parking_management/core/l10n/locale_cubit.dart';
import 'package:parking_management/core/security/auto_lock_cubit.dart';
import 'package:parking_management/core/storage/key_value_store.dart';
import 'package:parking_management/core/qr/qr_decoder.dart';
import 'package:parking_management/core/sync/sync_status_cubit.dart';
import 'package:parking_management/core/theme/theme_cubit.dart';
import 'package:parking_management/features/auth/application/auth_cubit.dart';
import 'package:parking_management/features/anomalies/application/anomalies_cubit.dart';
import 'package:parking_management/features/waitlist/application/public_waitlist_cubit.dart';
import 'package:parking_management/features/waitlist/application/waitlist_cubit.dart';
import 'package:parking_management/features/auth/domain/entities/auth_session.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';
import 'package:parking_management/core/lot/lot_context.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/features/audit/application/audit_cubit.dart';
import 'package:parking_management/features/diagnostics/application/diagnostics_cubit.dart';
import 'package:parking_management/features/evidence/application/evidence_cubit.dart';
import 'package:parking_management/features/home/application/dashboard_cubit.dart';
import 'package:parking_management/features/online_payments/application/online_payment_cubit.dart';
import 'package:parking_management/features/merchants/application/merchant_settlement_cubit.dart';
import 'package:parking_management/features/merchants/application/merchant_validation_cubit.dart';
import 'package:parking_management/features/merchants/application/merchants_cubit.dart';
import 'package:parking_management/features/pass_renewal/application/pass_renewal_cubit.dart';
import 'package:parking_management/features/lots/application/effective_role_cubit.dart';
import 'package:parking_management/features/lots/application/lots_cubit.dart';
import 'package:parking_management/features/lots/domain/entities/parking_lot.dart';
import 'package:parking_management/features/plate_scanning/domain/repositories/plate_image_capture.dart';
import 'package:parking_management/features/notifications/application/notifications_cubit.dart';
import 'package:parking_management/features/reservations/application/reservations_cubit.dart';
import 'package:parking_management/features/shifts/application/shift_cubit.dart';
import 'package:parking_management/features/settings/application/branding_cubit.dart';
import 'package:parking_management/features/users/application/users_cubit.dart';

import 'fake_auth_repository.dart';
import 'fake_check_out_repository.dart';
import 'fake_audit_repository.dart';
import 'fake_diagnostics_repository.dart';
import 'fake_category_repository.dart';
import 'fake_evidence_repository.dart';
import 'fake_key_value_store.dart';
import 'fake_notification_repository.dart';
import 'fake_online_payment_repository.dart';
import 'fake_merchant_repository.dart';
import 'fake_pass_renewal_repository.dart';
import 'fake_reservation_repository.dart';
import 'fake_settings_repository.dart';
import 'fake_lots_repository.dart';
import 'fake_shift_repository.dart';
import 'fake_user_repository.dart';
import 'fake_sync_outbox.dart';
import 'fake_anomaly_repository.dart';
import 'fake_public_waitlist_repository.dart';
import 'fake_waitlist_repository.dart';

class _NoopCapture implements PlateImageCapture {
  @override
  Future<XFile?> capture() async => null;
}

class _NoopQrDecoder implements QrDecoder {
  @override
  Future<String?> decode(Uint8List bytes) async => null;
}

AuthSession sessionFor(UserRole role, {bool platformAdmin = false}) =>
    AuthSession(
      user: User(
        id: 1,
        username: 'juan',
        displayName: 'Juan',
        role: role,
        isPlatformAdmin: platformAdmin,
      ),
      token: 'token',
    );

/// Pumps the real [ParkingApp] (router + shell) with fakes. Only the admin
/// `UsersCubit` and the home `DashboardCubit` are registered in get_it,
/// enough to exercise a sub-page.
///
/// The UI follows the role in the ACTIVE lot: by default the user belongs to
/// one lot with [role] as the membership role; pass [lots] to model several.
Future<AuthCubit> pumpApp(
  WidgetTester tester, {
  UserRole? role,
  bool platformAdmin = false,
  List<ParkingLot>? lots,
  Size size = const Size(400, 800),
  FakeSyncOutbox? outbox,
  ConnectivityCubit? connectivity,
  BrandingCubit? branding,
  FakeNotificationRepository? notifications,
  FakeCheckOutRepository? dashboardRepository,
  LocaleCubit? localeCubit,
  ThemeCubit? themeCubit,
  AutoLockCubit? autoLockCubit,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repository = FakeAuthRepository(
    sessionToRestore: role == null
        ? null
        : sessionFor(role, platformAdmin: platformAdmin),
  );
  await serviceLocator.reset();
  serviceLocator
    ..registerFactory<UsersCubit>(() => UsersCubit(EmptyUserRepository()))
    ..registerFactory<DashboardCubit>(
      () => DashboardCubit(dashboardRepository ?? FakeCheckOutRepository()),
    )
    ..registerFactory<NotificationsCubit>(
      () => NotificationsCubit(notifications ?? FakeNotificationRepository()),
    )
    ..registerFactory<ShiftCubit>(() => ShiftCubit(FakeShiftRepository()))
    ..registerFactory<AuditCubit>(() => AuditCubit(FakeAuditRepository()))
    ..registerFactory<DiagnosticsCubit>(
      () => DiagnosticsCubit(FakeDiagnosticsRepository()),
    )
    ..registerLazySingleton<LotsCubit>(
      () => LotsCubit(
        FakeLotsRepository(
          lots ?? [if (role != null) sampleLot(role: role.name)],
        ),
        LotContext(FakeKeyValueStore(), LotSession()),
      ),
    )
    ..registerSingleton<KeyValueStore>(FakeKeyValueStore())
    ..registerSingleton<PlateImageCapture>(_NoopCapture())
    ..registerSingleton<QrDecoder>(_NoopQrDecoder())
    ..registerFactory<ReservationsCubit>(
      () => ReservationsCubit(
        FakeReservationRepository(),
        FakeCategoryRepository(),
      ),
    )
    // The reservations board mounts the waitlist section next to the holds.
    ..registerFactory<WaitlistCubit>(
      () => WaitlistCubit(FakeWaitlistRepository()),
    )
    ..registerFactory<PublicWaitlistCubit>(
      () => PublicWaitlistCubit(FakePublicWaitlistRepository()),
    )
    ..registerFactory<AnomaliesCubit>(
      () => AnomaliesCubit(FakeAnomalyRepository()),
    )
    // /evidence is public and now also owns the pay-online panel.
    ..registerFactory<EvidenceCubit>(
      () => EvidenceCubit(FakeEvidenceRepository()),
    )
    ..registerFactory<OnlinePaymentCubit>(
      () => OnlinePaymentCubit(FakeOnlinePaymentRepository()),
    )
    // /renew is public and token-keyed.
    ..registerFactory<PassRenewalCubit>(
      () => PassRenewalCubit(FakePassRenewalRepository(offer: sampleOffer())),
    )
    // /validate is public and token-keyed; /merchants is admin-only.
    ..registerFactory<MerchantValidationCubit>(
      () => MerchantValidationCubit(
        FakePublicMerchantRepository(portalResult: samplePortal),
      ),
    )
    ..registerFactory<MerchantsCubit>(
      () => MerchantsCubit(FakeMerchantRepository()),
    )
    ..registerFactory<MerchantSettlementCubit>(
      () => MerchantSettlementCubit(FakeMerchantRepository()),
    );
  addTearDown(serviceLocator.reset);
  final syncOutbox = outbox ?? FakeSyncOutbox();
  final theme = themeCubit ?? ThemeCubit(FakeKeyValueStore());
  if (themeCubit == null) {
    addTearDown(theme.close);
  }
  final auth = AuthCubit(repository);
  await auth.restore();
  final syncStatus = SyncStatusCubit(syncOutbox, syncOutbox.remove);
  await syncStatus.load();
  final roles = EffectiveRoleCubit(auth, serviceLocator<LotsCubit>());
  addTearDown(roles.close);
  await tester.pumpWidget(
    ParkingApp(
      authCubit: auth,
      syncStatusCubit: syncStatus,
      brandingCubit: branding ?? BrandingCubit(FakeParkingSettingsRepository()),
      roleCubit: roles,
      connectivityCubit: connectivity,
      lotsCubit: serviceLocator<LotsCubit>(),
      themeCubit: theme,
      localeCubit: localeCubit,
      autoLockCubit: autoLockCubit,
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> goTo(WidgetTester tester, String location) async {
  final context = tester.element(find.byType(Scaffold).first);
  GoRouter.of(context).go(location);
  await tester.pumpAndSettle();
}
