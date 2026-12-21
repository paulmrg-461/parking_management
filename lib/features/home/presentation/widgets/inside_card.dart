import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../application/dashboard_cubit.dart';
import 'inside_row.dart';
import '../../../../core/widgets/kpi_header.dart';

/// First cars still inside, with a shortcut to the full check-out list.
class InsideCard extends StatelessWidget {
  const InsideCard({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DashboardCubit, DashboardState>(
      builder: (context, state) {
        if (state is! DashboardLoaded) {
          return const SizedBox.shrink();
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _InsideHeader(),
                _InsideList(state: state),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _InsideHeader extends StatelessWidget {
  const _InsideHeader();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return KpiHeader(
      icon: Icons.garage_outlined,
      title: l10n.openSessionsTitle,
      trailing: TextButton(
        onPressed: () => context.go('/check-out'),
        child: Text(l10n.homeInsideSeeAll),
      ),
    );
  }
}

class _InsideList extends StatelessWidget {
  const _InsideList({required this.state});

  final DashboardLoaded state;

  @override
  Widget build(BuildContext context) {
    if (state.sessions.isEmpty) {
      return Text(
        context.l10n.openSessionsEmpty,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return Column(
      children: [
        for (var i = 0; i < state.sessions.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          InsideRow(
            session: state.sessions[i],
            plate: state.plateOf(state.sessions[i]),
          ),
        ],
      ],
    );
  }
}
