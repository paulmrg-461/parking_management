import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/filter_bar.dart';
import '../../../../core/widgets/metric_card.dart';
import '../../../../core/widgets/search_field.dart';
import '../../application/monthly_passes_cubit.dart';

/// What the page filters by, and how to change it.
class PassFilters {
  const PassFilters({
    required this.search,
    required this.onSearch,
    required this.onlyActive,
    required this.onOnlyActive,
    required this.onClear,
  });

  final TextEditingController search;
  final ValueChanged<String> onSearch;
  final bool onlyActive;
  final ValueChanged<bool> onOnlyActive;
  final VoidCallback onClear;

  int get active =>
      (search.text.trim().isEmpty ? 0 : 1) + (onlyActive ? 1 : 0);
}

/// Totals and filters above the passes.
class PassesHeader extends StatelessWidget {
  const PassesHeader({super.key, required this.loaded, required this.filters});

  final MonthlyPassesLoaded loaded;
  final PassFilters filters;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _Summary(totals: _Totals.of(loaded)),
      const SizedBox(height: Space.md),
      _PassFilterBar(loaded: loaded, filters: filters),
    ],
  );
}

/// The same for a phone: one line per total. With a large text the filters wait
/// behind a button that tells how many are in use.
class PhonePassesHeader extends StatelessWidget {
  const PhonePassesHeader({
    super.key,
    required this.loaded,
    required this.filters,
    required this.open,
    required this.onToggle,
  });

  final MonthlyPassesLoaded loaded;
  final PassFilters filters;
  final bool open;

  /// Null when the filters always show.
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.sm,
    children: [
      _SummaryLines(totals: _Totals.of(loaded)),
      if (onToggle != null) _toggle(context.l10n),
      if (open || onToggle == null)
        _PassFilterBar(loaded: loaded, filters: filters),
    ],
  );

  /// One node for screen readers: name, count and whether it is open.
  Widget _toggle(AppLocalizations l10n) => MergeSemantics(
    child: Semantics(
      expanded: open,
      child: OutlinedButton.icon(
        key: const Key('passes_filters_toggle'),
        onPressed: onToggle,
        icon: Icon(open ? Icons.expand_less : Icons.tune),
        label: _label(l10n),
      ),
    ),
  );

  Widget _label(AppLocalizations l10n) => Text(
    filters.active == 0
        ? l10n.passFilters
        : l10n.passFiltersCount(filters.active),
    semanticsLabel: l10n.passFiltersActive(filters.active),
  );
}

class _PassFilterBar extends StatelessWidget {
  const _PassFilterBar({required this.loaded, required this.filters});

  final MonthlyPassesLoaded loaded;
  final PassFilters filters;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shown = loaded.passesMatching(
      filters.search.text,
      onlyActive: filters.onlyActive,
    );
    return FilterBar(
      summary: l10n.monthlyPassesCount(shown.length),
      onClear: filters.active == 0 ? null : filters.onClear,
      clearLabel: l10n.actionClearFilters,
      children: [
        SizedBox(
          width: 240,
          child: SearchField(
            label: l10n.monthlyPassesSearch,
            hint: l10n.monthlyPassesSearchHint,
            controller: filters.search,
            onChanged: filters.onSearch,
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Layout.minTouch),
          child: FilterChip(
            selected: filters.onlyActive,
            showCheckmark: false,
            avatar: const Icon(Icons.verified_outlined, size: 18),
            label: Text(l10n.monthlyPassesOnlyActive),
            onSelected: filters.onOnlyActive,
          ),
        ),
      ],
    );
  }
}

class _Totals {
  const _Totals({required this.active, required this.pending, this.due});

  factory _Totals.of(MonthlyPassesLoaded loaded) {
    final now = DateTime.now();
    final charges = loaded.pendingPayments;
    final due = charges.fold<int>(0, (sum, charge) => sum + charge.amount);
    return _Totals(
      active: loaded.monthlyPasses.where((pass) => pass.isValidAt(now)).length,
      pending: charges.length,
      due: charges.isEmpty ? null : Formatters.money(due),
    );
  }

  final int active;
  final int pending;
  final String? due;
}

class _Summary extends StatelessWidget {
  const _Summary({required this.totals});

  final _Totals totals;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: MetricCard(
              icon: Icons.verified_outlined,
              label: l10n.monthlyPassesActive,
              value: '${totals.active}',
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: MetricCard(
              icon: Icons.payments_outlined,
              label: l10n.monthlyPassPendingTitle,
              value: '${totals.pending}',
              caption: totals.due,
              tone: totals.due == null
                  ? MetricTone.neutral
                  : MetricTone.warning,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryLines extends StatelessWidget {
  const _SummaryLines({required this.totals});

  final _Totals totals;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = Theme.of(context).textTheme.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${l10n.monthlyPassesActive}: ${totals.active}', style: style),
        Text(
          [
            '${l10n.monthlyPassPendingTitle}: ${totals.pending}',
            ?totals.due,
          ].join(' · '),
          style: style,
        ),
      ],
    );
  }
}
