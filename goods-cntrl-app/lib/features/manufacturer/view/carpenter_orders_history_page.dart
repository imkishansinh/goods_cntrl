import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/order_item_qty_label.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/order.dart';
import '../launcher/carpenter_history_launchers.dart';
import '../navigation/manufacturer_navigator.dart';

class CarpenterOrdersHistoryPage extends StatefulWidget {
  const CarpenterOrdersHistoryPage({super.key, required this.args});

  final CarpenterOrdersHistoryArgs args;

  @override
  State<CarpenterOrdersHistoryPage> createState() =>
      _CarpenterOrdersHistoryPageState();
}

class _CarpenterOrdersHistoryPageState
    extends State<CarpenterOrdersHistoryPage> {
  final _orderRepo = getIt<OrderRepository>();
  final _navigator = getIt<ManufacturerNavigator>();

  List<OrderModel> _orders = const [];
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 0;
      });
    } else {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    }

    try {
      final nextPage = reset ? 0 : _page + 1;
      final res = await _orderRepo.getOrdersForManufacturer(
        widget.args.manufacturerBusinessId,
        orderType: OrderType.carpenter,
        carpenterUserId: widget.args.carpenterUserId,
        page: nextPage,
        pageSize: 20,
      );
      if (mounted) {
        setState(() {
          _orders = reset ? res.items : [..._orders, ...res.items];
          _page = nextPage;
          _hasMore = res.hasMore;
        });
      }
    } catch (e) {
      if (mounted && reset) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Carpenter Orders'),
            Text(
              widget.args.carpenterName,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => _load(reset: true),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'Could not load orders',
                  subtitle: _error!,
                  action: FilledButton(
                    onPressed: () => _load(reset: true),
                    child: const Text('Retry'),
                  ),
                )
              : PaginatedListView<OrderModel>(
                  items: _orders,
                  hasMore: _hasMore,
                  isLoadingMore: _loadingMore,
                  onRefresh: () => _load(reset: true),
                  onLoadMore: () => _load(reset: false),
                  emptyWidget: const EmptyStateView(
                    icon: Icons.receipt_long_outlined,
                    title: 'No orders yet',
                    subtitle: 'No orders placed by or for this Carpenter yet.',
                  ),
                  itemBuilder: (context, order, _) => Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _navigator.openOrderDetail(
                        context,
                        order: order,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    order.orderNumber,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                StatusBadge.order(order.status),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                if (order.dealerName != null)
                                  'Dealer: ${order.dealerName}',
                                'Distributor: ${order.distributorName ?? '-'}',
                              ].join(' • '),
                              style: theme.textTheme.bodySmall,
                            ),
                            if (order.items.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              for (final item in order.items)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.formattedProductDisplayName,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ),
                                      OrderItemQtyLabel(item: item),
                                    ],
                                  ),
                                ),
                            ],
                            if (order.guest != null)
                              Text(
                                'Customer: ${order.guest!.name}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              dateFmt.format(order.createdAt.toLocal()),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
    );
  }
}
