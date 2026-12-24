import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../lots/application/lots_cubit.dart';

/// Tells the page that the operator moved to another lot. Isolated tests may
/// not provide the lots.
class LotSwitchListener extends StatelessWidget {
  const LotSwitchListener({
    super.key,
    required this.onSwitched,
    required this.child,
  });

  final VoidCallback onSwitched;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final LotsCubit lots;
    try {
      lots = context.read<LotsCubit>();
    } on ProviderNotFoundException {
      return child;
    }
    return BlocListener<LotsCubit, LotsState>(
      bloc: lots,
      listenWhen: (previous, current) =>
          previous is LotsLoaded &&
          current is LotsLoaded &&
          previous.activeId != current.activeId,
      listener: (_, _) => onSwitched(),
      child: child,
    );
  }
}
