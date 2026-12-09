import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';

class SlotFilterChip extends StatelessWidget {
  const SlotFilterChip({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    // 48 dp tall tap targets for cabin tablets.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Layout.minTouch),
      child: ChoiceChip(
        avatar: Icon(icon, size: 18),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        onSelected: (_) => onSelected(),
      ),
    );
  }
}
