import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/widgets/manufacturer_offer_banner_card.dart';
import '../../../core/widgets/order_item_qty_label.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/order.dart';
import '../../kyc/view/widgets/kyc_nudge_banner.dart';
import '../launcher/order_detail_launcher.dart';
import 'widgets/complete_order_dialog.dart';
import 'widgets/order_timeline_widget.dart';

class OrderDetailPage extends StatefulWidget {
  const OrderDetailPage({super.key, required this.args});

  final OrderDetailArgs args;

  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage> {
  final _orderRepo = getIt<OrderRepository>();
  final _businessRepo = getIt<BusinessRepository>();

  late OrderModel _order;
  List<OrderStatusHistoryEntry> _timeline = const [];
  List<ManufacturerOrderOffer> _offers = const [];
  bool _loadingTimeline = true;
  String? _timelineError;
  bool _updating = false;
  bool _didUpdate = false;

  bool get _includeGuest =>
      widget.args.viewerRole != UserType.distributor &&
      widget.args.viewerRole != UserType.dealer;

  bool get _shouldLoadOffers =>
      (_order.isDistributorOrder || _order.isDealerOrder) &&
      widget.args.viewerRole != UserType.carpenter;

  @override
  void initState() {
    super.initState();
    _order = widget.args.order;
    _loadTimeline();
    _loadOffers();
  }

  Future<void> _loadOffers() async {
    if (!_shouldLoadOffers) return;
    try {
      final list = await _businessRepo.getVisibleManufacturerOrderOffers(
        manufacturerIds: [_order.manufacturerBusinessId],
      );
      if (mounted) {
        setState(() => _offers = list);
      }
    } catch (_) {}
  }

  Future<void> _refreshAll() async {
    try {
      final freshOrder = await _orderRepo.getOrderById(
        _order.id,
        includeGuest: _includeGuest,
      );
      if (freshOrder != null && mounted) {
        setState(() => _order = freshOrder);
      }
    } catch (_) {
      // Keep current order snapshot if refresh fails; timeline error is shown below.
    }
    await _loadTimeline();
  }

  Future<void> _loadTimeline() async {
    setState(() {
      _loadingTimeline = true;
      _timelineError = null;
    });
    try {
      final entries = await _orderRepo.getOrderStatusHistory(_order.id);
      if (mounted) {
        setState(() => _timeline = entries);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _timelineError = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _loadingTimeline = false);
      }
    }
  }

  Future<void> _updateStatus(OrderStatus newStatus) async {
    if (!_order.canRoleAct(widget.args.viewerRole)) return;
    if (widget.args.viewerRole == UserType.distributor ||
        widget.args.viewerRole == UserType.dealer) {
      final allowed = await ensureKycVerifiedOrPrompt(
        context,
        actionDescription: 'update order statuses',
      );
      if (!allowed || !mounted) return;
    }
    if (newStatus == OrderStatus.completed) {
      await _showCompleteOrderDialog();
      return;
    }

    setState(() => _updating = true);
    try {
      await _orderRepo.updateOrderStatus(
        orderId: _order.id,
        status: newStatus,
      );
      _didUpdate = true;
      await _refreshAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Order ${_order.orderNumber} marked ${newStatus.label}',
            ),
          ),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _showCompleteOrderDialog() async {
    final result = await showCompleteOrderDialog(
      context,
      orderNumber: _order.orderNumber,
    );
    if (result == null || !mounted) return;
    setState(() => _updating = true);
    try {
      await _orderRepo.updateOrderStatus(
        orderId: _order.id,
        status: OrderStatus.completed,
        paymentStatus:
            result.paymentPending ? PaymentStatus.pending : PaymentStatus.paid,
        paymentDueDate: result.paymentDueDate,
        paymentNotes: result.paymentNotes,
      );
      _didUpdate = true;
      await _refreshAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Order ${_order.orderNumber} completed')),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _markPaid() async {
    if (!_order.canRoleAct(widget.args.viewerRole)) return;
    if (widget.args.viewerRole == UserType.distributor ||
        widget.args.viewerRole == UserType.dealer) {
      final allowed = await ensureKycVerifiedOrPrompt(
        context,
        actionDescription: 'mark payments as paid',
      );
      if (!allowed || !mounted) return;
    }
    setState(() => _updating = true);
    try {
      await _orderRepo.markPaymentPaid(_order.id);
      _didUpdate = true;
      await _refreshAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Payment marked Paid for ${_order.orderNumber}'),
          ),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');
    final role = widget.args.viewerRole;
    final canActOnOrder = _order.canRoleAct(role);
    final canCallCarpenter = _order.isCarpenterOrder &&
        (role == UserType.manufacturer ||
            role == UserType.distributor ||
            role == UserType.dealer);
    final showGuest = _includeGuest && _order.guest != null;
    final activeOffers = _offers.where((o) => o.hasActiveOffers).toList();

    return PopScope<OrderDetailResult>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(OrderDetailResult(updated: _didUpdate));
        } else {
          final fallbackHome = switch (role) {
            UserType.manufacturer => '/manufacturer/orders',
            UserType.distributor => '/distributor/orders',
            UserType.dealer => '/dealer/orders',
            UserType.carpenter => '/carpenter/orders',
            _ => '/manufacturer/orders',
          };
          context.go(fallbackHome);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_order.orderNumber),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh),
              onPressed: _updating ? null : _refreshAll,
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _refreshAll,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Order Summary Header
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _order.orderNumber,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          StatusBadge.order(_order.status),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusBadge(
                            label: _order.orderType.label,
                            color: _order.isDistributorOrder
                                ? Colors.teal
                                : _order.isDealerOrder
                                    ? Colors.deepOrange.shade700
                                    : Colors.deepPurple,
                          ),
                          Text(
                            'Created ${dateFmt.format(_order.createdAt.toLocal())}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                      if (_order.placedOnBehalf) ...[
                        const SizedBox(height: 8),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar:
                              const Icon(Icons.person_pin_outlined, size: 16),
                          label: Text(
                            _order.isViaDealer
                                ? 'Placed by Dealer on behalf'
                                : 'Placed by Distributor on behalf',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Parties Details
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Order Parties',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      _DetailRow(
                        label: 'Manufacturer',
                        value: _order.manufacturerName ?? '-',
                      ),
                      const SizedBox(height: 8),
                      _DetailRow(
                        label: 'Distributor',
                        value: _order.distributorName ?? '-',
                      ),
                      if (_order.isDealerOrder ||
                          _order.isViaDealer ||
                          _order.dealerName != null) ...[
                        const SizedBox(height: 8),
                        _DetailRow(
                          label: 'Dealer',
                          value: _order.dealerName ?? '-',
                        ),
                      ],
                      if (_order.isCarpenterOrder) ...[
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: _DetailRow(
                                label: 'Carpenter',
                                value: _order.carpenterName ?? '-',
                                subtitle: canCallCarpenter
                                    ? _order.carpenterMobile
                                    : null,
                              ),
                            ),
                            if (canCallCarpenter &&
                                _order.carpenterMobile != null &&
                                _order.carpenterMobile!.trim().isNotEmpty)
                              IconButton.filledTonal(
                                tooltip: 'Call Carpenter',
                                icon: const Icon(Icons.call),
                                onPressed: () => launchPhoneCall(
                                  context,
                                  _order.carpenterMobile!,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Order Items
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Items (${_order.items.length})',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      for (var i = 0; i < _order.items.length; i++) ...[
                        if (i > 0) const Divider(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _order.items[i].formattedProductDisplayName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if ((_order.items[i].productDimension !=
                                              null &&
                                          _order.items[i].productDimension!
                                              .trim()
                                              .isNotEmpty) ||
                                      (_order.items[i].productThickness !=
                                              null &&
                                          _order.items[i].productThickness!
                                              .trim()
                                              .isNotEmpty) ||
                                      (_order.items[i].productFinishingCode !=
                                              null &&
                                          _order.items[i].productFinishingCode!
                                              .trim()
                                              .isNotEmpty) ||
                                      (_order.items[i].productSku != null &&
                                          _order.items[i].productSku!
                                              .trim()
                                              .isNotEmpty)) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        if (_order.items[i].productSku !=
                                                null &&
                                            _order.items[i].productSku!
                                                .trim()
                                                .isNotEmpty)
                                          _SpecPill(
                                            icon: Icons.tag_outlined,
                                            label: _order.items[i].productSku!
                                                .trim(),
                                          ),
                                        if (_order.items[i]
                                                    .productFinishingCode !=
                                                null &&
                                            _order.items[i]
                                                .productFinishingCode!
                                                .trim()
                                                .isNotEmpty)
                                          _SpecPill(
                                            icon: Icons.texture_outlined,
                                            label: _order.items[i]
                                                .productFinishingCode!
                                                .trim(),
                                          ),
                                        if (_order.items[i].productDimension !=
                                                null &&
                                            _order.items[i].productDimension!
                                                .trim()
                                                .isNotEmpty)
                                          _SpecPill(
                                            icon: Icons.straighten_outlined,
                                            label: _order
                                                .items[i].productDimension!
                                                .trim(),
                                          ),
                                        if (_order.items[i].productThickness !=
                                                null &&
                                            _order.items[i].productThickness!
                                                .trim()
                                                .isNotEmpty)
                                          _SpecPill(
                                            icon: Icons.layers_outlined,
                                            label: _order
                                                .items[i].productThickness!
                                                .trim(),
                                          ),
                                      ],
                                    ),
                                  ],
                                  if (_order.items[i].unitNote != null &&
                                      _order.items[i].unitNote!
                                          .trim()
                                          .isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      _order.items[i].unitNote!.trim(),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            OrderItemQtyLabel(item: _order.items[i]),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              if (_order.notes != null && _order.notes!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Order Notes',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(_order.notes!.trim()),
                      ],
                    ),
                  ),
                ),
              ],

              if (activeOffers.isNotEmpty) ...[
                const SizedBox(height: 12),
                ManufacturerOfferBannerCard(offers: activeOffers),
              ],

              if (_order.paymentStatus != PaymentStatus.notApplicable) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Payment',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                            StatusBadge.payment(_order.paymentStatus),
                          ],
                        ),
                        if (_order.paymentDueDate != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Due Date: ${DateFormat('dd MMM yyyy').format(_order.paymentDueDate!)}',
                          ),
                        ],
                        if (_order.paymentNotes != null &&
                            _order.paymentNotes!.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text('Notes: ${_order.paymentNotes!.trim()}'),
                        ],
                        if (canActOnOrder &&
                            _order.paymentStatus == PaymentStatus.pending) ...[
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.tonalIcon(
                              onPressed: _updating ? null : _markPaid,
                              icon: const Icon(Icons.check),
                              label: const Text('Mark Paid'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],

              if (showGuest) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Guest / Customer Reference',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 10),
                        _DetailRow(
                          label: 'Name',
                          value: _order.guest!.name,
                        ),
                        if (_order.guest!.mobile != null &&
                            _order.guest!.mobile!.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          _DetailRow(
                            label: 'Mobile',
                            value: _order.guest!.mobile!.trim(),
                          ),
                        ],
                        if (_order.guest!.formattedAddress != null) ...[
                          const SizedBox(height: 6),
                          _DetailRow(
                            label: 'Address',
                            value: _order.guest!.formattedAddress!,
                          ),
                        ],
                        if (_order.guest!.notes != null &&
                            _order.guest!.notes!.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          _DetailRow(
                            label: 'Notes',
                            value: _order.guest!.notes!.trim(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],

              // Role-scoped Status Actions (Distributor -> Carpenter Orders, Manufacturer -> Distributor Orders)
              if (canActOnOrder &&
                  (_order.status == OrderStatus.ordered ||
                      _order.status == OrderStatus.pending ||
                      _order.status == OrderStatus.accepted)) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Update Status',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),
                        _buildDistributorActions(),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // Order History Timeline
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Order Timeline',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 14),
                      if (_loadingTimeline)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: CircularProgressIndicator(),
                          ),
                        )
                      else if (_timelineError != null)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Could not load order timeline.',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              onPressed: _loadTimeline,
                              child: const Text('Retry'),
                            ),
                          ],
                        )
                      else
                        OrderTimelineWidget(entries: _timeline),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDistributorActions() {
    switch (_order.status) {
      case OrderStatus.ordered:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed:
                  _updating ? null : () => _updateStatus(OrderStatus.rejected),
              child: const Text('Reject'),
            ),
            OutlinedButton(
              onPressed:
                  _updating ? null : () => _updateStatus(OrderStatus.pending),
              child: const Text('Mark Pending'),
            ),
            FilledButton(
              onPressed:
                  _updating ? null : () => _updateStatus(OrderStatus.accepted),
              child: const Text('Accept'),
            ),
          ],
        );
      case OrderStatus.pending:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _updating
                    ? null
                    : () => _updateStatus(OrderStatus.rejected),
                child: const Text('Reject'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: _updating
                    ? null
                    : () => _updateStatus(OrderStatus.accepted),
                child: const Text('Accept'),
              ),
            ),
          ],
        );
      case OrderStatus.accepted:
        return FilledButton.icon(
          onPressed:
              _updating ? null : () => _updateStatus(OrderStatus.completed),
          icon: const Icon(Icons.check_circle_outline),
          label: const Text('Complete Order'),
        );
      case OrderStatus.completed:
      case OrderStatus.rejected:
        return const SizedBox.shrink();
    }
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.subtitle,
  });

  final String label;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
        if (subtitle != null && subtitle!.trim().isNotEmpty)
          Text(
            subtitle!.trim(),
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _SpecPill extends StatelessWidget {
  const _SpecPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ],
      ),
    );
  }
}
