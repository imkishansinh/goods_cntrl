import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/goods_cntrl_brand.dart';
import '../../../core/widgets/order_item_qty_label.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/profile_avatar_button.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/order.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../navigation/carpenter_navigator.dart';

class CarpenterOrdersTab extends StatefulWidget {
  const CarpenterOrdersTab({super.key});

  @override
  State<CarpenterOrdersTab> createState() => _CarpenterOrdersTabState();
}

class _CarpenterOrdersTabState extends State<CarpenterOrdersTab> {
  final _orderRepo = getIt<OrderRepository>();
  final _businessRepo = getIt<BusinessRepository>();
  final _navigator = getIt<CarpenterNavigator>();
  OrderStatus? _selectedStatus;
  List<OrderModel> _orders = const [];
  int _distributorCount = 0;
  int _manufacturerCount = 0;
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _orderRepo.ordersRevision.addListener(_onRevision);
    _load(reset: true);
  }

  @override
  void dispose() {
    _orderRepo.ordersRevision.removeListener(_onRevision);
    super.dispose();
  }

  void _onRevision() => _load(reset: true);

  Future<void> _load({required bool reset}) async {
    final userId = context.read<AuthBloc>().state.profile?.id;
    if (userId == null) return;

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
      final orderFuture = _orderRepo.getOrdersForCarpenter(
        userId,
        status: _selectedStatus,
        page: nextPage,
      );
      final countsFuture = reset
          ? _businessRepo
              .getCarpenterOrderPartners()
              .then(
                (partners) => (
                  distributorCount: partners.length,
                  manufacturerCount: partners
                      .expand((p) => p.manufacturerIds)
                      .toSet()
                      .length,
                ),
              )
              .catchError(
                (_) => (
                  distributorCount: _distributorCount,
                  manufacturerCount: _manufacturerCount,
                ),
              )
          : Future.value((
              distributorCount: _distributorCount,
              manufacturerCount: _manufacturerCount,
            ));

      final res = await orderFuture;
      final counts = await countsFuture;
      if (mounted) {
        setState(() {
          _orders = reset ? res.items : [..._orders, ...res.items];
          _distributorCount = counts.distributorCount;
          _manufacturerCount = counts.manufacturerCount;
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
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    return Scaffold(
      appBar: AppBar(
        leading: const ProfileAvatarButton(),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Orders'),
            SizedBox(width: 8),
            RoleBadgePill(role: UserType.carpenter),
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
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All'),
                  selected: _selectedStatus == null,
                  onSelected: (_) {
                    setState(() => _selectedStatus = null);
                    _load(reset: true);
                  },
                ),
                const SizedBox(width: 8),
                ...OrderStatus.values.map(
                  (s) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(s.label),
                      selected: _selectedStatus == s,
                      onSelected: (_) {
                        setState(() => _selectedStatus = s);
                        _load(reset: true);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? EmptyStateView(
                        icon: Icons.error_outline,
                        title: 'Could not load orders',
                        subtitle: _error,
                        action: OutlinedButton(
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
                          title: 'No orders found',
                          subtitle:
                              'Explore products in the Catalog tab to submit an order request.',
                        ),
                        itemBuilder: (context, order, _) {
                          final showDistributor = _distributorCount > 1 ||
                              _orders
                                      .map((o) => o.distributorBusinessId)
                                      .toSet()
                                      .length >
                                  1;
                          final showManufacturer = _manufacturerCount > 1 ||
                              _orders
                                      .map((o) => o.manufacturerBusinessId)
                                      .toSet()
                                      .length >
                                  1;
                          return Card(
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
                                              fontSize: 16,
                                            ),
                                          ),
                                        ),
                                        StatusBadge.order(order.status),
                                      ],
                                    ),
                                    if (order.dealerName != null ||
                                        showDistributor ||
                                        showManufacturer)
                                      const SizedBox(height: 6),
                                    if (order.dealerName != null)
                                      Text('Dealer: ${order.dealerName}'),
                                    if (showDistributor)
                                      Text(
                                        'Distributor: ${order.distributorName ?? '-'}',
                                      ),
                                    if (showManufacturer)
                                      Text(
                                        'Manufacturer: ${order.manufacturerName ?? '-'}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    const Divider(height: 18),
                                    ...order.items.map(
                                      (item) => Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 6),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                item.formattedProductDisplayName,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            OrderItemQtyLabel(item: item),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (order.guest != null) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        'Guest Ref: ${order.guest!.name}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            dateFmt.format(
                                              order.createdAt.toLocal(),
                                            ),
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right,
                                          size: 18,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
