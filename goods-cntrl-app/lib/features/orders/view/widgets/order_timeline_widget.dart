import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../domain/enums/app_enums.dart';
import '../../../../domain/models/order.dart';

class OrderTimelineWidget extends StatelessWidget {
  const OrderTimelineWidget({
    super.key,
    required this.entries,
  });

  final List<OrderStatusHistoryEntry> entries;

  Color _statusColor(OrderStatus status) {
    return switch (status) {
      OrderStatus.ordered => Colors.indigo,
      OrderStatus.pending => Colors.orange,
      OrderStatus.accepted => Colors.blue,
      OrderStatus.completed => Colors.green,
      OrderStatus.rejected => Colors.red,
    };
  }

  IconData _statusIcon(OrderStatus status) {
    return switch (status) {
      OrderStatus.ordered => Icons.shopping_bag_outlined,
      OrderStatus.pending => Icons.hourglass_top_rounded,
      OrderStatus.accepted => Icons.thumb_up_alt_outlined,
      OrderStatus.completed => Icons.check_circle_outline,
      OrderStatus.rejected => Icons.cancel_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Text(
        'No status updates recorded yet.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      );
    }

    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        for (var i = 0; i < entries.length; i++)
          _TimelineTile(
            entry: entries[i],
            color: _statusColor(entries[i].toStatus),
            icon: _statusIcon(entries[i].toStatus),
            formattedTime: dateFmt.format(entries[i].createdAt.toLocal()),
            isLast: i == entries.length - 1,
            lineColor: colorScheme.outlineVariant,
          ),
      ],
    );
  }
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({
    required this.entry,
    required this.color,
    required this.icon,
    required this.formattedTime,
    required this.isLast,
    required this.lineColor,
  });

  final OrderStatusHistoryEntry entry;
  final Color color;
  final IconData icon;
  final String formattedTime;
  final bool isLast;
  final Color lineColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: 0.6),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(icon, size: 15, color: color),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: lineColor,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.toStatus.label,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                      Text(
                        formattedTime,
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'By ${entry.actorDisplayLabel}',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (entry.note != null && entry.note!.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      entry.note!.trim(),
                      style: textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
