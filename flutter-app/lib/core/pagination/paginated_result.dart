class PaginatedResult<T> {
  const PaginatedResult({
    required this.items,
    required this.hasMore,
    required this.page,
    required this.pageSize,
  });

  static const int defaultPageSize = 20;

  final List<T> items;
  final bool hasMore;
  final int page;
  final int pageSize;

  /// Helper for the `limit = pageSize + 1` pattern so `hasMore` is exact without a COUNT query.
  factory PaginatedResult.fromFetchedRows(
    List<T> fetched, {
    required int page,
    required int pageSize,
  }) {
    final hasMore = fetched.length > pageSize;
    final trimmed = hasMore ? fetched.sublist(0, pageSize) : fetched;
    return PaginatedResult<T>(
      items: trimmed,
      hasMore: hasMore,
      page: page,
      pageSize: pageSize,
    );
  }
}
