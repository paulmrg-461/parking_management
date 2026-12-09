import 'package:flutter/material.dart';

import '../money/money.dart';

/// An amount in the active lot currency (`$150.000`, `US$12.50`,
/// `R$ 12,50`), with tabular figures so columns line up.
class MoneyText extends StatelessWidget {
  const MoneyText(this.amount, {super.key, this.style});

  final int amount;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(
    Money.format(amount),
    style: (style ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}
