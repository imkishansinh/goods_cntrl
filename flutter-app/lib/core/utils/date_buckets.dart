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
  if (uri != null && uri.pathSegments.isNotEmpty) {
    final inviteIdx = uri.pathSegments.indexOf('invite');
    if (inviteIdx != -1 && inviteIdx + 1 < uri.pathSegments.length) {
      return uri.pathSegments[inviteIdx + 1].trim().toUpperCase();
    }
    if (uri.scheme == 'goodsctrl' && uri.host == 'invite') {
      return uri.pathSegments.first.trim().toUpperCase();
    }
  }
  return trimmed.toUpperCase();
}
