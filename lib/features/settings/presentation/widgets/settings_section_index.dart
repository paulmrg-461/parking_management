import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';

typedef SettingsSection = (IconData icon, String label, GlobalKey anchor);

/// On wide screens the form is long: a chip index jumps to each block.
class SettingsSectionIndex extends StatelessWidget {
  const SettingsSectionIndex({
    super.key,
    required this.sections,
    required this.onJump,
  });

  final List<SettingsSection> sections;
  final ValueChanged<GlobalKey> onJump;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (icon, label, key) in sections) ...[
            ActionChip(
              avatar: Icon(icon, size: 18),
              label: Text(label),
              onPressed: () => onJump(key),
            ),
            const SizedBox(width: Space.sm),
          ],
        ],
      ),
    );
  }
}
