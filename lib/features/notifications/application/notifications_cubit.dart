import 'dart:async';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../domain/entities/app_notification.dart';
import '../domain/repositories/notification_repository.dart';

enum NotificationsStatus { initial, loading, loaded, failure }

class NotificationsState extends Equatable {
  const NotificationsState({
    this.status = NotificationsStatus.initial,
    this.items = const [],
    this.error,
    this.latestArrived,
    this.actionError,
  });

  final NotificationsStatus status;
  final List<AppNotification> items;
  final Failure? error;

  /// Set exactly when a realtime insert arrives (used for the in-app banner).
  final AppNotification? latestArrived;
  final Failure? actionError;

  int get unreadCount => items.where((item) => !item.isRead).length;

  NotificationsState copyWith({
    NotificationsStatus? status,
    List<AppNotification>? items,
    Failure? error,
    AppNotification? latestArrived,
    Failure? actionError,
  }) => NotificationsState(
    status: status ?? this.status,
    items: items ?? this.items,
    error: error,
    latestArrived: latestArrived ?? this.latestArrived,
    actionError: actionError,
  );

  @override
  List<Object?> get props => [status, items, error, latestArrived, actionError];
}

class NotificationsCubit extends ResilientCubit<NotificationsState> {
  NotificationsCubit(this._repository) : super(const NotificationsState());

  final NotificationRepository _repository;
  StreamSubscription<AppNotification>? _subscription;
  bool _started = false;

  /// Loads the inbox and subscribes to live inserts. Safe to call once.
  Future<void> start(int? userId) async {
    if (_started) {
      return;
    }
    _started = true;
    _subscription = _repository
        .watch(userId)
        .listen(
          _onIncoming,
          onError: (_) {
            // Realtime reconnects on its own; the next load catches up.
          },
        );
    await load();
  }

  Future<void> load() async {
    final known = {for (final item in state.items) item.id};
    emit(state.copyWith(status: NotificationsStatus.loading, error: null));
    try {
      final items = await _repository.load();
      emit(
        NotificationsState(
          status: NotificationsStatus.loaded,
          items: _merge(items, known),
        ),
      );
    } on Failure catch (failure) {
      emit(state.copyWith(status: NotificationsStatus.failure, error: failure));
    }
  }

  /// The [loaded] page plus what happened while it was on its way: live
  /// arrivals (not [known] when it was asked for) and items already read.
  List<AppNotification> _merge(List<AppNotification> loaded, Set<int> known) {
    final ids = {for (final item in loaded) item.id};
    final shown = {for (final item in state.items) item.id: item};
    return [
      for (final item in state.items)
        if (!known.contains(item.id) && !ids.contains(item.id)) item,
      for (final item in loaded) _latest(shown[item.id], item),
    ];
  }

  /// A grouped notice that grows keeps its id, gets a newer date and is unread
  /// again: the newer version wins, and only the same version stays read.
  AppNotification _latest(AppNotification? shown, AppNotification loaded) {
    if (shown == null || loaded.createdAt.isAfter(shown.createdAt)) {
      return loaded;
    }
    return shown.createdAt.isAfter(loaded.createdAt)
        ? shown
        : loaded.copyWith(isRead: loaded.isRead || shown.isRead);
  }

  Future<void> markRead(int id) =>
      _markRead((item) => item.id == id, ids: [id]);

  Future<void> markAllRead() => _markRead((_) => true);

  /// Optimistic; a failure only reverts the items that this call changed.
  Future<void> _markRead(
    bool Function(AppNotification item) matches, {
    List<int>? ids,
  }) async {
    final changed = {
      for (final item in state.items)
        if (!item.isRead && matches(item)) item.id,
    };
    emit(state.copyWith(items: _withRead(changed, true), actionError: null));
    try {
      await _repository.markRead(ids: ids);
    } on Failure catch (failure) {
      emit(
        state.copyWith(items: _withRead(changed, false), actionError: failure),
      );
    }
  }

  List<AppNotification> _withRead(Set<int> ids, bool isRead) => [
    for (final item in state.items)
      ids.contains(item.id) ? item.copyWith(isRead: isRead) : item,
  ];

  void clearActionError() => emit(state.copyWith(actionError: null));

  void _onIncoming(AppNotification notification) {
    final shown = state.items
        .where((item) => item.id == notification.id)
        .firstOrNull;
    if (shown != null && !notification.createdAt.isAfter(shown.createdAt)) {
      return;
    }
    emit(
      state.copyWith(
        status: NotificationsStatus.loaded,
        items: [
          notification,
          for (final item in state.items)
            if (item.id != notification.id) item,
        ],
        // A notice that grew is not announced again: no banner per exit.
        latestArrived: shown == null ? notification : null,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
