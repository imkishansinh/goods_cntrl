import 'package:flutter/material.dart';

import '../../domain/enums/app_enums.dart';

/// Shared horizontal filter chip bar for all Orders tabs.
/// Uses [OrderStatusFilter.values] as the single source of truth.
class OrderStatusFilterBar extends StatelessWidget {
  const OrderStatusFilterBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final OrderStatusFilter selected;
  final ValueChanged<OrderStatusFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          for (var i = 0; i < OrderStatusFilter.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            FilterChip(
              label: Text(OrderStatusFilter.values[i].label),
              selected: selected == OrderStatusFilter.values[i],
              onSelected: (_) {
                if (selected != OrderStatusFilter.values[i]) {
                  onSelected(OrderStatusFilter.values[i]);
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}
