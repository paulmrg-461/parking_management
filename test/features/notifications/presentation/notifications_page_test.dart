import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/notifications/application/notifications_cubit.dart';
import 'package:parking_management/features/notifications/application/web_push_service.dart';
import 'package:parking_management/features/notifications/domain/entities/app_notification.dart';
import 'package:parking_management/features/notifications/presentation/notification_bell.dart';
import 'package:parking_management/features/notifications/presentation/notifications_page.dart';

import '../../../helpers/fake_notification_repository.dart';
import '../../../helpers/test_app.dart';

AppNotification _notification(int id) => AppNotification(
  id: id,
  type: 'check_out',
  title: 'Vehículo ABC$id salió',
  body: 'Salida registrada. Cobro: \$5000',
  createdAt: DateTime.utc(2026, 10, 23, 12, id),
);

void main() {
  testWidgets('Success: lists notifications and marks one read on tap', (
    tester,
  ) async {
    final repository = FakeNotificationRepository(
      items: [_notification(1), _notification(2)],
    );
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notificaciones'), findsOneWidget);
    expect(find.text('Vehículo ABC1 salió'), findsOneWidget);
    expect(find.textContaining('· Salida'), findsWidgets);

    await tester.tap(find.text('Vehículo ABC1 salió'));
    await tester.pumpAndSettle();

    expect(repository.markedIds, [1]);
  });

  testWidgets('Success: an online payment alert uses its own type label', (
    tester,
  ) async {
    final repository = FakeNotificationRepository(
      items: [
        AppNotification(
          id: 9,
          type: 'online_payment',
          title: 'Pago en línea',
          body: r'ABC123 pagó $6.000 en línea.',
          createdAt: DateTime.utc(2026, 11, 17, 12),
        ),
      ],
    );
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Pago en línea'), findsWidgets);
    expect(find.byIcon(Icons.qr_code_2_outlined), findsWidgets);
  });

  testWidgets('Failure: empty inbox shows its empty state', (tester) async {
    final repository = FakeNotificationRepository();
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bandeja vacía'), findsOneWidget);
    expect(
      find.text(
        'Los avisos de entradas, salidas, turnos y mensualidades aparecerán aquí.',
      ),
      findsOneWidget,
    );
    expect(find.text('Ver registros'), findsOneWidget);
  });

  testWidgets('Success: the unread filter hides read notifications', (
    tester,
  ) async {
    final repository = FakeNotificationRepository(
      items: [
        _notification(1),
        AppNotification(
          id: 2,
          type: 'check_in',
          title: 'Vehículo XYZ2 entró',
          body: 'Ingreso registrado',
          createdAt: DateTime.now(),
          isRead: true,
        ),
      ],
    );
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Vehículo XYZ2 entró'), findsOneWidget);

    await tester.tap(find.text('No leídas'));
    await tester.pumpAndSettle();

    expect(find.text('Vehículo XYZ2 entró'), findsNothing);
    expect(find.text('Vehículo ABC1 salió'), findsOneWidget);
    expect(find.textContaining('· Salida'), findsWidgets);
  });

  testWidgets('Success: notifications are grouped by day', (tester) async {
    final repository = FakeNotificationRepository(
      items: [
        AppNotification(
          id: 3,
          type: 'check_in',
          title: 'Vehículo HOY3 entró',
          body: 'Ingreso registrado',
          createdAt: DateTime.now(),
        ),
        _notification(1),
      ],
    );
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Anteriores'), findsOneWidget);
  });

  testWidgets('Success: the type filter narrows the inbox', (tester) async {
    final repository = FakeNotificationRepository(
      items: [
        _notification(1),
        AppNotification(
          id: 4,
          type: 'check_in',
          title: 'Vehículo XYZ4 entró',
          body: 'Ingreso registrado',
          createdAt: DateTime.now(),
        ),
      ],
    );
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Vehículo ABC1 salió'), findsOneWidget);
    await tester.tap(find.byTooltip('Filtrar notificaciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrada'));
    await tester.pumpAndSettle();

    expect(find.text('Vehículo ABC1 salió'), findsNothing);
    expect(find.text('Vehículo XYZ4 entró'), findsOneWidget);
  });

  testWidgets('A11y: inbox rows and filters meet touch and contrast', (
    tester,
  ) async {
    final repository = FakeNotificationRepository(
      items: [_notification(1), _notification(2)],
    );
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  });

  testWidgets('Security: the bell exposes the unread count', (tester) async {
    final repository = FakeNotificationRepository(items: [_notification(1)]);
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: Scaffold(appBar: AppBar(actions: const [NotificationBell()])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('Success: a supported browser push service can be enabled', (
    tester,
  ) async {
    final service = _FakeWebPushService();
    await tester.pumpWidget(
      testApp(Scaffold(body: WebPushToggle(service: service))),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notificaciones del navegador'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(service.enableCalls, 1);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('Failure: a denied permission keeps the switch off', (
    tester,
  ) async {
    final service = _FakeWebPushService(grant: false);
    await tester.pumpWidget(
      testApp(Scaffold(body: WebPushToggle(service: service))),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(
      find.text('El navegador no dio permiso para las notificaciones'),
      findsOneWidget,
    );
  });

  testWidgets('Security: without a push service the toggle stays hidden', (
    tester,
  ) async {
    await tester.pumpWidget(testApp(const Scaffold(body: WebPushToggle())));
    await tester.pumpAndSettle();

    expect(find.text('Notificaciones del navegador'), findsNothing);
  });

  testWidgets('Success: every alert type shows its own label, and the '
      'waitlist filter covers both events', (tester) async {
    const types = {
      'waitlist_joined': 'Lista de espera',
      'waitlist_offer': 'Lista de espera',
      'cash_anomaly': 'Anomalía de caja',
      'feedback_low': 'Calificación baja',
      'device_offline': 'Dispositivos',
      'bay_mismatch': 'Sensores de bahía',
    };
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeNotificationRepository(
      items: [
        for (final (index, type) in types.keys.indexed)
          AppNotification(
            id: index + 1,
            type: type,
            title: 'Aviso de $type',
            body: 'b',
            createdAt: DateTime.utc(2026, 12, 22, 12),
          ),
      ],
    );
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in types.values) {
      expect(find.textContaining('· $label'), findsWidgets, reason: label);
    }

    await tester.tap(find.byIcon(Icons.tune));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lista de espera').last);
    await tester.pumpAndSettle();
    expect(find.text('Aviso de waitlist_joined'), findsOneWidget);
    expect(find.text('Aviso de waitlist_offer'), findsOneWidget);
    expect(find.text('Aviso de cash_anomaly'), findsNothing);
  });

  testWidgets('Success: a back-dated exit notice has its label and icon', (
    tester,
  ) async {
    final repository = FakeNotificationRepository(
      items: [
        AppNotification(
          id: 9,
          type: 'exit_backdated',
          title: 'Salidas con hora anterior: 2',
          body: 'Ana registró 2 salidas',
          createdAt: DateTime.utc(2026, 12, 24, 12),
        ),
      ],
    );
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('· Salida con hora anterior'), findsOneWidget);
    expect(find.byIcon(Icons.history_toggle_off), findsWidgets);
    expect(find.byIcon(Icons.notifications), findsNothing);
  });

  testWidgets('Success: a free exit notice has its label and icon', (
    tester,
  ) async {
    final repository = FakeNotificationRepository(
      items: [
        AppNotification(
          id: 10,
          type: 'exit_free_validation',
          title: 'Salidas sin cobro por convenio: 2',
          body: 'Ana registró 2 salidas',
          createdAt: DateTime.utc(2026, 12, 24, 12),
        ),
      ],
    );
    final cubit = NotificationsCubit(repository);
    await cubit.start(1);
    addTearDown(cubit.close);
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const NotificationsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('· Salida sin cobro'), findsOneWidget);
    expect(find.byIcon(Icons.money_off_outlined), findsWidgets);
    expect(find.byIcon(Icons.notifications), findsNothing);
  });
}

class _FakeWebPushService implements WebPushService {
  _FakeWebPushService({this.grant = true});

  @override
  bool get supported => true;
  final bool grant;
  bool enabled = false;
  int enableCalls = 0;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<bool> enable() async {
    enableCalls++;
    enabled = grant;
    return grant;
  }

  @override
  Future<void> disable() async {
    enabled = false;
  }
}
