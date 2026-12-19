import 'package:flutter/material.dart';

import '../../domain/models/order.dart';

/// Clean, readable quantity pill (e.g., `× 10`), without legacy unit text.
class OrderItemQtyLabel extends StatelessWidget {
  const OrderItemQtyLabel({super.key, required this.item});

  final OrderItemModel item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '× ${item.formattedQuantity}',
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}
