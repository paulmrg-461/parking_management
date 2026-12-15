import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/state/submission.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/filter_bar.dart';
import '../../../core/widgets/list_page_scaffold.dart';
import '../../../core/widgets/load_more_tile.dart';
import '../../../core/widgets/plate_text.dart';
import '../../../core/widgets/search_field.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../../core/widgets/staggered_list_item.dart';
import '../../../core/widgets/submission_listener.dart';
import '../../categories/domain/entities/category.dart';
import '../application/vehicles_cubit.dart';
import '../domain/entities/vehicle.dart';
import 'create_vehicle_dialog.dart';
import 'edit_vehicle_dialog.dart';

class VehiclesPage extends StatefulWidget {
  const VehiclesPage({super.key, this.onCheckIn, this.onHistory});

  /// Opens check-in with the plate prefilled (injectable for widget tests).
  final void Function(BuildContext context, String plate)? onCheckIn;

  /// Opens the vehicle history (injectable for widget tests).
  final void Function(BuildContext context, String plate)? onHistory;

  @override
  State<VehiclesPage> createState() => _VehiclesPageState();
}

class _VehiclesPageState extends State<VehiclesPage> {
  @override
  void initState() {
    super.initState();
    unawaited(context.read<VehiclesCubit>().load());
  }

  @override
  Widget build(BuildContext context) {
    return ListPageScaffold(
      title: context.l10n.vehiclesTitle,
      addTooltip: context.l10n.vehicleAddTooltip,
      onAdd: () => _showCreateDialog(context),
      onRefresh: context.read<VehiclesCubit>().load,
      body: SubmissionListener<VehiclesCubit, VehiclesState>(
        submissionOf: _submissionOf,
        onSuccess: _onSuccess,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(Space.md),
              child: FilterBar(
                summary: switch (context.watch<VehiclesCubit>().state) {
                  VehiclesLoaded(:final total, :final vehicles) =>
                    context.l10n.vehiclesCount(total ?? vehicles.length),
                  _ => null,
                },
                children: [
                  SizedBox(
                    width: 260,
                    child: SearchField(
                      fieldKey: const Key('vehicles_search'),
                      label: context.l10n.vehiclesSearch,
                      hint: context.l10n.vehiclesSearchHint,
                      onChanged: context.read<VehiclesCubit>().search,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: BlocBuilder<VehiclesCubit, VehiclesState>(
                buildWhen: (previous, current) =>
                    previous is! VehiclesLoaded ||
                    current is! VehiclesLoaded ||
                    previous.vehicles != current.vehicles ||
                    previous.categoryNames != current.categoryNames ||
                    previous.hasMore != current.hasMore ||
                    previous.loadingMore != current.loadingMore ||
                    previous.query != current.query,
                builder: (context, state) => AsyncView<VehiclesLoaded>(
                  status: _status(context, state),
                  builder: (loaded) => _VehicleList(
                    state: loaded,
                    onHistory: widget.onHistory ?? _openHistory,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  AsyncStatus<VehiclesLoaded> _status(
    BuildContext context,
    VehiclesState state,
  ) => switch (state) {
    VehiclesInitial() || VehiclesLoading() => const AsyncLoading(),
    VehiclesFailure(:final message, :final failure) => AsyncFailed(
      context.l10n.errorText(message, failure),
      context.read<VehiclesCubit>().load,
    ),
    VehiclesLoaded(:final vehicles, :final query) when vehicles.isEmpty =>
      AsyncEmpty(
        query.isEmpty
            ? context.l10n.vehiclesEmpty
            : context.l10n.vehiclesNoMatch(query),
        icon: Icons.directions_car_outlined,
        action: query.isEmpty
            ? FilledButton.icon(
                onPressed: () => _showCreateDialog(context),
                icon: const Icon(Icons.add),
                label: Text(context.l10n.vehicleAddTooltip),
              )
            : null,
      ),
    final VehiclesLoaded loaded => AsyncReady(loaded),
  };

  static Submission? _submissionOf(VehiclesState state) =>
      state is VehiclesLoaded ? state.submission : null;

  void _onSuccess(BuildContext context, Object? result) {
    if (result is! Vehicle) {
      return;
    }
    final l10n = context.l10n;
    final state = context.read<VehiclesCubit>().state;
    final action = state is VehiclesLoaded ? state.lastAction : null;
    if (action == VehiclesAction.updated) {
      showInfoSnack(context, l10n.vehicleUpdated(result.plate));
      return;
    }
    showActionSnack(
      context,
      message: l10n.vehicleCreated(result.plate),
      actionLabel: l10n.vehicleCheckInAction,
      onAction: () =>
          (widget.onCheckIn ?? _checkInWithPlate)(context, result.plate),
    );
  }

  void _showCreateDialog(BuildContext context) {
    final cubit = context.read<VehiclesCubit>();
    final state = cubit.state;
    final options = state is VehiclesLoaded
        ? state.categories
        : const <Category>[];
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) =>
            CreateVehicleDialog(categories: options, onCreate: cubit.create),
      ),
    );
  }
}

void _checkInWithPlate(BuildContext context, String plate) =>
    context.push('/check-in?plate=${Uri.encodeQueryComponent(plate)}');

void _openHistory(BuildContext context, String plate) =>
    context.push('/history?plate=${Uri.encodeQueryComponent(plate)}');

class _VehicleList extends StatelessWidget {
  const _VehicleList({required this.state, required this.onHistory});

  final VehiclesLoaded state;
  final void Function(BuildContext context, String plate) onHistory;

  @override
  Widget build(BuildContext context) {
    final vehicles = state.vehicles;
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: Space.xxl * 2),
      itemCount: vehicles.length + (state.hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == vehicles.length) {
          return LoadMoreTile(
            loading: state.loadingMore,
            onLoad: context.read<VehiclesCubit>().loadMore,
          );
        }
        return StaggeredListItem(
          key: ValueKey(vehicles[index].id),
          index: index,
          child: _VehicleTile(
            vehicle: vehicles[index],
            categoryName: _categoryName(context, vehicles[index]),
            onHistory: onHistory,
          ),
        );
      },
    );
  }

  String _categoryName(BuildContext context, Vehicle vehicle) =>
      state.categoryNames[vehicle.categoryId] ??
      context.l10n.categoryFallback(vehicle.categoryId);
}

class _VehicleTile extends StatelessWidget {
  const _VehicleTile({
    required this.vehicle,
    required this.categoryName,
    required this.onHistory,
  });

  final Vehicle vehicle;
  final String categoryName;
  final void Function(BuildContext context, String plate) onHistory;

  String get _subtitle => [
    categoryName,
    ?vehicle.brand,
    ?vehicle.color,
    ?vehicle.ownerName,
  ].where((part) => part.isNotEmpty).join(' · ');

  void _edit(BuildContext context) {
    if (vehicle.id == null) {
      return;
    }
    final cubit = context.read<VehiclesCubit>();
    final state = cubit.state;
    final categories = state is VehiclesLoaded
        ? state.categories
        : const <Category>[];
    unawaited(showDialog<void>(
      context: context,
      builder: (_) => EditVehicleDialog(
        existing: vehicle,
        categories: categories,
        onSave: cubit.update,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(Space.md, Space.xs, Space.md, Space.xs),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: () => _edit(context),
        leading: CircleAvatar(
          backgroundColor: scheme.surfaceContainerHighest,
          child: Icon(
            Icons.directions_car_outlined,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
        ),
        title: PlateText(vehicle.plate),
        subtitle: Text(_subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIconButton(
              icon: Icons.history,
              tooltip: l10n.vehicleHistoryAction,
              onPressed: () => onHistory(context, vehicle.plate),
            ),
            AppIconButton(
              icon: Icons.edit_outlined,
              tooltip: l10n.vehicleEditTooltip(vehicle.plate),
              onPressed: vehicle.id == null ? null : () => _edit(context),
            ),
            AppIconButton(
              icon: Icons.delete_outline,
              tooltip: l10n.vehicleDeleteTooltip(vehicle.plate),
              onPressed: vehicle.id == null
                  ? null
                  : () => _confirmDelete(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final cubit = context.read<VehiclesCubit>();
    final l10n = context.l10n;
    final confirmed = await ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: l10n.vehicleDeleteTitle,
        body: l10n.vehicleDeleteBody(vehicle.plate),
        confirmLabel: l10n.actionDelete,
        destructive: true,
      ),
    );
    if (confirmed) {
      await cubit.delete(vehicle.id!);
    }
  }
}
