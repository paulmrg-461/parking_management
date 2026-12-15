import 'package:flutter/material.dart';

/// Integer stepper for the numeric settings sheets: a label, the value and
/// −/+ buttons that respect the allowed range and step.
class NumberStepper extends StatelessWidget {
  const NumberStepper({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
    this.enabled = true,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton(
          tooltip: '−',
          onPressed: !enabled || value <= min
              ? null
              : () => onChanged(value - step < min ? min : value - step),
          icon: const Icon(Icons.remove),
        ),
        SizedBox(width: 64, child: Text('$value', textAlign: TextAlign.center)),
        IconButton(
          tooltip: '+',
          onPressed: !enabled || value >= max
              ? null
              : () => onChanged(value + step > max ? max : value + step),
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
