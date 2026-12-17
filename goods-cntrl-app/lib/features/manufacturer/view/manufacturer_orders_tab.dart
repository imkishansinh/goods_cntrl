import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/text_input_rules.dart';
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
import '../../notifications/view/notification_bell_button.dart';
import '../navigation/manufacturer_navigator.dart';

class ManufacturerOrdersTab extends StatefulWidget {
  const ManufacturerOrdersTab({super.key});

  @override
  State<ManufacturerOrdersTab> createState() => _ManufacturerOrdersTabState();
}

class _ManufacturerOrdersTabState extends State<ManufacturerOrdersTab> {
  final _orderRepo = getIt<OrderRepository>();
  final _navigator = getIt<ManufacturerNavigator>();
  OrderType _selectedOrderType = OrderType.distributor;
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

  Future<void> _updateStatus(OrderModel order, OrderStatus newStatus) async {
    if (!order.canRoleAct(UserType.manufacturer)) return;
    if (newStatus == OrderStatus.completed) {
      await _showCompleteOrderDialog(order);
      return;
    }

    try {
      await _orderRepo.updateOrderStatus(orderId: order.id, status: newStatus);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Order ${order.orderNumber} marked ${newStatus.label}'),
          ),
        );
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
    var paymentPending = false;
    var dueDate = DateTime.now().add(const Duration(days: 7));
    final notesCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Complete ${order.orderNumber}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Payment Pending?'),
                  subtitle: const Text('Set a payment due date reminder'),
                  value: paymentPending,
                  onChanged: (v) => setDialogState(() => paymentPending = v),
                ),
                if (paymentPending) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: dueDate,
                        firstDate:
                            DateTime.now().subtract(const Duration(days: 30)),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setDialogState(() => dueDate = picked);
                      }
                    },
                    icon: const Icon(Icons.calendar_today),
                    label: Text(
                      'Due Date: ${DateFormat('dd MMM yyyy').format(dueDate)}',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    inputFormatters: [TextInputRules.addressOrNotesFormatter],
                    decoration: const InputDecoration(
                      labelText: 'Payment Notes (Optional)',
                      hintText: 'e.g. Pending ₹45,000',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Complete Order'),
            ),
          ],
        ),
      ),
    );

    final paymentNotes = notesCtrl.text;
    notesCtrl.dispose();

    if (confirmed != true || !mounted) return;
    try {
      await _orderRepo.updateOrderStatus(
        orderId: order.id,
        status: OrderStatus.completed,
        paymentStatus:
            paymentPending ? PaymentStatus.pending : PaymentStatus.paid,
        paymentDueDate: paymentPending ? dueDate : null,
        paymentNotes: paymentPending ? paymentNotes : null,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Order ${order.orderNumber} completed')),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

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
      final res = await _orderRepo.getOrdersForManufacturer(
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
            RoleBadgePill(role: UserType.manufacturer),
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
      body: Column(
        children: [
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
                    value: OrderType.distributor,
                    label: Text(
                      'Distributor Orders',
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
                  ButtonSegment(
                    value: OrderType.carpenter,
                    label: Text(
                      'Carpenter Orders',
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
                        onRefresh: () => _load(reset: true),
                        onLoadMore: () => _load(reset: false),
                        emptyWidget: const EmptyStateView(
                          icon: Icons.receipt_long_outlined,
                          title: 'No orders yet',
                          subtitle:
                              'Orders submitted for your products will appear here.',
                        ),
                        itemBuilder: (context, order, _) => Card(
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
                                  const SizedBox(height: 6),
                                  Text(
                                    'Distributor: ${order.distributorName ?? '-'}',
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                  if (order.isCarpenterOrder)
                                    Text(
                                      'Carpenter: ${order.carpenterName ?? '-'}'
                                      '${order.placedOnBehalf ? ' (placed by Distributor)' : ''}',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  const Divider(height: 18),
                                  ...order.items.map(
                                    (item) => Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              item.productName ?? 'Product',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          OrderItemQtyLabel(item: item),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (order.guest != null) ...[
                                    const SizedBox(height: 8),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .secondaryContainer
                                            .withValues(alpha: 0.5),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Guest / Customer Reference (Private)',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text('Name: ${order.guest!.name}'),
                                          if (order.guest!.mobile != null)
                                            Text('Mobile: ${order.guest!.mobile}'),
                                          if (order.guest!.formattedAddress != null)
                                            Text(
                                              'Address: ${order.guest!.formattedAddress}',
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  if (order.canRoleAct(UserType.manufacturer)) ...[
                                    const SizedBox(height: 10),
                                    _buildManufacturerActionRow(order),
                                  ],
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          dateFmt.format(order.createdAt.toLocal()),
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
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildManufacturerActionRow(OrderModel order) {
    switch (order.status) {
      case OrderStatus.ordered:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => _updateStatus(order, OrderStatus.rejected),
              child: const Text('Reject'),
            ),
            OutlinedButton(
              onPressed: () => _updateStatus(order, OrderStatus.pending),
              child: const Text('Mark Pending'),
            ),
            FilledButton(
              onPressed: () => _updateStatus(order, OrderStatus.accepted),
              child: const Text('Accept'),
            ),
          ],
        );
      case OrderStatus.pending:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _updateStatus(order, OrderStatus.rejected),
                child: const Text('Reject'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: () => _updateStatus(order, OrderStatus.accepted),
                child: const Text('Accept'),
              ),
            ),
          ],
        );
      case OrderStatus.accepted:
        return FilledButton.icon(
          onPressed: () => _updateStatus(order, OrderStatus.completed),
          icon: const Icon(Icons.check_circle_outline),
          label: const Text('Complete Order'),
        );
      case OrderStatus.completed:
      case OrderStatus.rejected:
        return const SizedBox.shrink();
    }
  }
}
