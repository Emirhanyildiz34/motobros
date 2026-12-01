import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Sürüklenebilir alt sayfalar için tutamaç.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 42,
        height: 4,
        margin: const EdgeInsets.only(top: 10, bottom: 14),
        decoration: BoxDecoration(
          color: AppColors.rail,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}
