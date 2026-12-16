import 'package:flutter/material.dart';

import '../../domain/enums/app_enums.dart';
import '../utils/date_buckets.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  factory StatusBadge.order(OrderStatus status) {
    final color = switch (status) {
      OrderStatus.ordered => Colors.indigo,
      OrderStatus.pending => Colors.orange,
      OrderStatus.accepted => Colors.blue,
      OrderStatus.completed => Colors.green,
      OrderStatus.rejected => Colors.red,
    };
    return StatusBadge(label: status.label, color: color);
  }

  factory StatusBadge.access(AccessStatus status) {
    final color = switch (status) {
      AccessStatus.active => Colors.green,
      AccessStatus.pending => Colors.orange,
      AccessStatus.inactive => Colors.grey,
      AccessStatus.blocked => Colors.red,
    };
    return StatusBadge(label: status.label, color: color);
  }

  factory StatusBadge.payment(PaymentStatus status) {
    final color = switch (status) {
      PaymentStatus.paid => Colors.green,
      PaymentStatus.pending => Colors.deepOrange,
      PaymentStatus.notApplicable => Colors.grey,
    };
    return StatusBadge(label: status.label, color: color);
  }

  factory StatusBadge.dueBucket(PaymentDueBucket bucket) {
    final color = switch (bucket) {
      PaymentDueBucket.overdue => Colors.red,
      PaymentDueBucket.nextWeek => Colors.deepOrange,
      PaymentDueBucket.thisMonth => Colors.amber.shade800,
      PaymentDueBucket.nextMonth => Colors.blue,
      PaymentDueBucket.later => Colors.grey,
    };
    return StatusBadge(label: bucket.label, color: color);
  }

  factory StatusBadge.kyc(KycStatus? status) {
    if (status == null) {
      return const StatusBadge(label: 'Not Submitted', color: Colors.grey);
    }
    final color = switch (status) {
      KycStatus.submitted => Colors.orange,
      KycStatus.verified => Colors.green,
      KycStatus.rejected => Colors.red,
    };
    return StatusBadge(label: status.label, color: color);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
