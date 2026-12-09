import 'package:flutter/material.dart';

import '../../../../core/widgets/plate_text.dart';

class SheetTitle extends StatelessWidget {
  const SheetTitle({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: PlateText(text, size: PlateSize.large));
}
