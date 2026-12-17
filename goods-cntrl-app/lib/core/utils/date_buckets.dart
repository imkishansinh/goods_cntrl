enum PaymentDueBucket {
  overdue('Overdue'),
  nextWeek('Next Week'),
  thisMonth('This Month'),
  nextMonth('Next Month'),
  later('Later');

  const PaymentDueBucket(this.label);
  final String label;
}

PaymentDueBucket classifyPaymentDueDate(DateTime dueDate, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final todayDate = DateTime(today.year, today.month, today.day);
  final due = DateTime(dueDate.year, dueDate.month, dueDate.day);

  if (due.isBefore(todayDate)) {
    return PaymentDueBucket.overdue;
  }

  final nextWeekEnd = todayDate.add(const Duration(days: 7));
  if (!due.isAfter(nextWeekEnd)) {
    return PaymentDueBucket.nextWeek;
  }

  if (due.year == todayDate.year && due.month == todayDate.month) {
    return PaymentDueBucket.thisMonth;
  }

  final nextMonthYear = todayDate.month == 12 ? todayDate.year + 1 : todayDate.year;
  final nextMonth = todayDate.month == 12 ? 1 : todayDate.month + 1;
  if (due.year == nextMonthYear && due.month == nextMonth) {
    return PaymentDueBucket.nextMonth;
  }

  return PaymentDueBucket.later;
}

/// Extracts an invite code (e.g. `GC-8F3K2A`) from either a raw code or a URL/QR string.
String extractInviteCode(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';

  final uri = Uri.tryParse(trimmed);
  if (uri != null) {
    final segments =
        uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();
    final inviteIdx = segments.indexWhere((s) => s.toLowerCase() == 'invite');
    if (inviteIdx != -1 && inviteIdx + 1 < segments.length) {
      return segments[inviteIdx + 1].trim().toUpperCase();
    }
    final scheme = uri.scheme.toLowerCase();
    if ((scheme == 'goodscntrl' || scheme == 'goodsctrl') &&
        uri.host.toLowerCase() == 'invite') {
      if (segments.isNotEmpty) {
        return segments.first.trim().toUpperCase();
      }
      final queryCode =
          uri.queryParameters['code'] ?? uri.queryParameters['invite'];
      if (queryCode != null && queryCode.trim().isNotEmpty) {
        return queryCode.trim().toUpperCase();
      }
    }
  }
  return trimmed.toUpperCase();
}
