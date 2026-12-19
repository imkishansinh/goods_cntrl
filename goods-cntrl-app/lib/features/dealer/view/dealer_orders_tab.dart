import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/goods_cntrl_brand.dart';
import '../../../core/widgets/order_item_qty_label.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/profile_avatar_button.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/order.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../kyc/view/widgets/kyc_nudge_banner.dart';
import '../../notifications/view/notification_bell_button.dart';
import '../../orders/view/widgets/complete_order_dialog.dart';
import '../navigation/dealer_navigator.dart';

class DealerOrdersTab extends StatefulWidget {
  const DealerOrdersTab({super.key});

  @override
  State<DealerOrdersTab> createState() => _DealerOrdersTabState();
}

class _DealerOrdersTabState extends State<DealerOrdersTab> {
  final _orderRepo = getIt<OrderRepository>();
  final _navigator = getIt<DealerNavigator>();

  OrderType _selectedOrderType = OrderType.carpenter;
  OrderStatus? _selectedStatus;
  List<OrderModel> _orders = const [];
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
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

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
      final res = await _orderRepo.getOrdersForDealer(
        business.id,
        status: _selectedStatus,
        orderType: _selectedOrderType,
        page: nextPage,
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

  Future<void> _createOrder() async {
    final isDealerOrder = _selectedOrderType == OrderType.dealer;
    final allowed = await ensureKycVerifiedOrPrompt(
      context,
      actionDescription: isDealerOrder
          ? 'place orders to Distributors'
          : 'place orders for Carpenters',
    );
    if (!allowed || !mounted) return;

    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

    final res = isDealerOrder
        ? await _navigator.openCreateDealerOrder(
            context,
            dealerBusinessId: business.id,
          )
        : await _navigator.openCreateOrderForCarpenter(
            context,
            dealerBusinessId: business.id,
          );
    if (res?.created == true && mounted) {
      _load(reset: true);
    }
  }

  Future<void> _updateStatus(OrderModel order, OrderStatus newStatus) async {
    final allowed = await ensureKycVerifiedOrPrompt(
      context,
      actionDescription: 'update order statuses',
    );
    if (!allowed || !mounted) return;
    if (newStatus == OrderStatus.completed) {
      await _showCompleteOrderDialog(order);
      return;
    }

    try {
      await _orderRepo.updateOrderStatus(orderId: order.id, status: newStatus);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('Order ${order.orderNumber} marked ${newStatus.label}'),
          ),
        );
        _load(reset: true);
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  Future<void> _showCompleteOrderDialog(OrderModel order) async {
    final result = await showCompleteOrderDialog(
      context,
      orderNumber: order.orderNumber,
    );
    if (result == null || !mounted) return;
    try {
      await _orderRepo.updateOrderStatus(
        orderId: order.id,
        status: OrderStatus.completed,
        paymentStatus:
            result.paymentPending ? PaymentStatus.pending : PaymentStatus.paid,
        paymentDueDate: result.paymentDueDate,
        paymentNotes: result.paymentNotes,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Order ${order.orderNumber} completed')),
        );
        _load(reset: true);
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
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
            RoleBadgePill(role: UserType.dealer),
          ],
        ),
        actions: [
          const NotificationBellButton(),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => _load(reset: true),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createOrder,
        icon: const Icon(Icons.add_shopping_cart),
        label: Text(
          _selectedOrderType == OrderType.dealer
              ? 'Order from Distributor'
              : 'Order for Carpenter',
        ),
      ),
      body: Column(
        children: [
          const KycNudgeBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<OrderType>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
                segments: const [
                  ButtonSegment(
                    value: OrderType.carpenter,
                    label: Text(
                      'Carpenter Orders',
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                  ButtonSegment(
                    value: OrderType.dealer,
                    label: Text(
                      'My Orders',
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                ],
                selected: {_selectedOrderType},
                onSelectionChanged: (sel) {
                  setState(() => _selectedOrderType = sel.first);
                  _load(reset: true);
                },
              ),
            ),
          ),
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
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                        onRefresh: () => _load(reset: true),
                        onLoadMore: () => _load(reset: false),
                        emptyWidget: EmptyStateView(
                          icon: Icons.receipt_long_outlined,
                          title: 'No orders found',
                          subtitle: _selectedOrderType == OrderType.dealer
                              ? 'Place stock orders directly to your connected Distributor.'
                              : 'Carpenter order requests appear here, or tap + to order on behalf of a Carpenter.',
                        ),
                        itemBuilder: (context, order, _) => _DealerOrderCard(
                          order: order,
                          dateFmt: dateFmt,
                          onTap: () => _navigator.openOrderDetail(
                            context,
                            order: order,
                          ),
                          onUpdateStatus: (status) =>
                              _updateStatus(order, status),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _DealerOrderCard extends StatelessWidget {
  const _DealerOrderCard({
    required this.order,
    required this.dateFmt,
    required this.onTap,
    required this.onUpdateStatus,
  });

  final OrderModel order;
  final DateFormat dateFmt;
  final VoidCallback onTap;
  final ValueChanged<OrderStatus> onUpdateStatus;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
              const SizedBox(height: 6),
              if (order.isCarpenterOrder)
                Text(
                  'Carpenter: ${order.carpenterName ?? '-'} (${order.carpenterMobile ?? ''})',
                ),
              if (order.isDealerOrder)
                Text('Distributor: ${order.distributorName ?? '-'}'),
              Text(
                'Manufacturer: ${order.manufacturerName ?? '-'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Divider(height: 18),
              ...order.items.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(item.formattedProductDisplayName)),
                      const SizedBox(width: 10),
                      OrderItemQtyLabel(item: item),
                    ],
                  ),
                ),
              ),
              if (order.notes != null && order.notes!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Note: ${order.notes}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (order.paymentStatus != PaymentStatus.notApplicable) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    StatusBadge.payment(order.paymentStatus),
                    if (order.paymentDueDate != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        'Due: ${DateFormat('dd MMM yyyy').format(order.paymentDueDate!)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              if (order.canRoleAct(UserType.dealer)) ...[
                const SizedBox(height: 10),
                _buildActionRow(),
              ],
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      dateFmt.format(order.createdAt.toLocal()),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionRow() {
    switch (order.status) {
      case OrderStatus.ordered:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => onUpdateStatus(OrderStatus.rejected),
              child: const Text('Reject'),
            ),
            OutlinedButton(
              onPressed: () => onUpdateStatus(OrderStatus.pending),
              child: const Text('Mark Pending'),
            ),
            FilledButton(
              onPressed: () => onUpdateStatus(OrderStatus.accepted),
              child: const Text('Accept'),
            ),
          ],
        );
      case OrderStatus.pending:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => onUpdateStatus(OrderStatus.rejected),
                child: const Text('Reject'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: () => onUpdateStatus(OrderStatus.accepted),
                child: const Text('Accept'),
              ),
            ),
          ],
        );
      case OrderStatus.accepted:
        return FilledButton.icon(
          onPressed: () => onUpdateStatus(OrderStatus.completed),
          icon: const Icon(Icons.check_circle_outline),
          label: const Text('Complete Order'),
        );
      case OrderStatus.completed:
      case OrderStatus.rejected:
        return const SizedBox.shrink();
    }
  }
}
