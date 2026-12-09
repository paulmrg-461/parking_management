import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/vehicle_groups.dart';
import '../../../categories/domain/entities/category.dart';
import '../../../home/application/dashboard_cubit.dart';
import '../../../pricing/presentation/price_quote_chip.dart';
import '../../application/vehicle_lookup_cubit.dart';

/// Registration of an unknown plate: category (chips up to five options, a
/// dropdown beyond), plus optional color and brand. Full categories are
/// disabled from the dashboard capacity snapshot.
class RegistrationForm extends StatelessWidget {
  const RegistrationForm({
    super.key,
    required this.lookup,
    required this.categoryId,
    required this.onCategory,
    required this.colorController,
    required this.brandController,
  });

  /// Up to this many categories are shown as one-tap chips; more fall back
  /// to the dropdown so the form does not grow a wall of chips.
  static const maxCategoryChips = 5;

  final VehicleLookupNotFound lookup;
  final int? categoryId;
  final ValueChanged<int?> onCategory;
  final TextEditingController colorController;
  final TextEditingController brandController;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final capacity = _CategoryCapacity.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.newVehicle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: Space.sm),
        _categories(context, capacity),
        const SizedBox(height: Space.md),
        TextField(
          controller: colorController,
          decoration: InputDecoration(labelText: l10n.colorOptional),
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: Space.md),
        TextField(
          controller: brandController,
          decoration: InputDecoration(labelText: l10n.brandOptional),
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
        ),
      ],
    );
  }

  Widget _categories(BuildContext context, _CategoryCapacity capacity) {
    if (lookup.categories.isEmpty) {
      return Text(
        context.l10n.categoriesEmpty,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );
    }
    return lookup.categories.length <= maxCategoryChips
        ? _chips(context, capacity)
        : _dropdown(context, capacity);
  }

  String _hint(BuildContext context, _CategoryCapacity capacity) =>
      capacity.full.isEmpty
      ? context.l10n.categoryRequiredHelper
      : context.l10n.categoryFullHint;

  Widget _chips(BuildContext context, _CategoryCapacity capacity) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PriceQuoteChip(),
        Text(context.l10n.fieldCategory, style: theme.textTheme.labelLarge),
        const SizedBox(height: Space.xs),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final category in lookup.categories)
              if (category.id case final id?)
                _chip(context, capacity, category, id),
          ],
        ),
        const SizedBox(height: Space.xs),
        Text(
          _hint(context, capacity),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _chip(
    BuildContext context,
    _CategoryCapacity capacity,
    Category category,
    int id,
  ) => ChoiceChip(
    key: ValueKey('check_in_category_$id'),
    selected: categoryId == id,
    showCheckmark: false,
    label: Text(capacity.label(context, category)),
    // A full category cannot take another car.
    onSelected: capacity.full.contains(id) ? null : (_) => onCategory(id),
  );

  Widget _dropdown(BuildContext context, _CategoryCapacity capacity) {
    return DropdownButtonFormField<int>(
      isExpanded: true,
      key: ObjectKey(lookup),
      initialValue: categoryId,
      decoration: InputDecoration(
        labelText: context.l10n.fieldCategory,
        helperText: _hint(context, capacity),
      ),
      items: [
        for (final category in lookup.categories)
          if (category.id != null)
            DropdownMenuItem(
              value: category.id,
              enabled: !capacity.full.contains(category.id),
              child: Text(capacity.label(context, category)),
            ),
      ],
      onChanged: onCategory,
    );
  }
}

/// Capacity snapshot of the dashboard: which categories are full and how
/// many bays their group has left. Empty when the snapshot is unavailable.
class _CategoryCapacity {
  const _CategoryCapacity(this._state);

  final DashboardLoaded? _state;

  factory _CategoryCapacity.of(BuildContext context) {
    try {
      final state = context.watch<DashboardCubit>().state;
      return _CategoryCapacity(state is DashboardLoaded ? state : null);
    } on ProviderNotFoundException {
      // Isolated tests may not provide the dashboard cubit.
      return const _CategoryCapacity(null);
    }
  }

  /// Category ids that already reached their capacity (reservations
  /// included). With group spaces configured, a category is only blocked when
  /// its whole group (cars + pickups, or motorcycles) is full.
  Set<int> get full {
    final state = _state;
    if (state == null) {
      return const {};
    }
    return {
      for (final category in state.categories)
        if (category.isFull ||
            (state.capacity.carsFull && isCarGroup(category.name)) ||
            (state.capacity.motosFull && isMotoGroup(category.name)))
          category.categoryId,
    };
  }

  /// Remaining spaces for the group, when the site configured it; `null`
  /// means "no limit / unknown" and the option stays plain.
  int? _remaining(String categoryName) {
    final capacity = _state?.capacity;
    if (capacity == null) {
      return null;
    }
    if (isCarGroup(categoryName) && capacity.carCapacity > 0) {
      return capacity.carFree;
    }
    if (isMotoGroup(categoryName) && capacity.motoCapacity > 0) {
      return capacity.motoFree;
    }
    return null;
  }

  String label(BuildContext context, Category category) {
    final l10n = context.l10n;
    if (full.contains(category.id)) {
      return '${category.name} · ${l10n.errorCategoryFull}';
    }
    final remaining = _remaining(category.name);
    final availability = remaining == null
        ? null
        : remaining <= 0
        ? l10n.categoryNoSpots
        : l10n.categorySpotsLeft(remaining);
    return [category.name, ?availability].join(' · ');
  }
}
