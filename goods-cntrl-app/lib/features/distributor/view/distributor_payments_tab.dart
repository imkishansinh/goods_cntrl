import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/date_buckets.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/goods_cntrl_brand.dart';
import '../../../core/widgets/manufacturer_offer_banner_card.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/profile_avatar_button.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/order.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../kyc/view/widgets/kyc_nudge_banner.dart';
import '../navigation/distributor_navigator.dart';

class DistributorPaymentsTab extends StatefulWidget {
  const DistributorPaymentsTab({super.key});

  @override
  State<DistributorPaymentsTab> createState() => _DistributorPaymentsTabState();
}

class _DistributorPaymentsTabState extends State<DistributorPaymentsTab> {
  final _orderRepo = getIt<OrderRepository>();
  final _businessRepo = getIt<BusinessRepository>();
  final _navigator = getIt<DistributorNavigator>();
  PaymentDueBucket? _selectedBucket;
  List<OrderModel> _orders = const [];
  List<ManufacturerOrderOffer> _offers = const [];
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
      final ordersFuture = _orderRepo.getOrdersForDistributor(
        business.id,
        actionableReceivablesOnly: true,
        pendingPaymentsOnly: true,
        page: nextPage,
      );
      final offersFuture = reset
          ? _businessRepo
              .getVisibleManufacturerOrderOffers()
              .catchError((_) => _offers)
          : Future.value(_offers);

      final res = await ordersFuture;
      final offers = await offersFuture;
      if (mounted) {
        setState(() {
          _orders = reset ? res.items : [..._orders, ...res.items];
          _offers = offers;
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

  Future<void> _markPaid(OrderModel order) async {
    final allowed = await ensureKycVerifiedOrPrompt(
      context,
      actionDescription: 'mark payments as paid',
    );
    if (!allowed || !mounted) return;
    try {
      await _orderRepo.markPaymentPaid(order.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Payment marked Paid for ${order.orderNumber}')),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _orders.where((o) {
      if (_selectedBucket == null) return true;
      if (o.paymentDueDate == null) return false;
      return classifyPaymentDueDate(o.paymentDueDate!) == _selectedBucket;
    }).toList();
    final activeOffers = _offers.where((o) => o.hasActiveOffers).toList();

    return Scaffold(
      appBar: AppBar(
        leading: const ProfileAvatarButton(),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Reminders'),
            SizedBox(width: 8),
            RoleBadgePill(role: UserType.distributor),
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
          if (activeOffers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: ManufacturerOfferBannerCard(
                offers: activeOffers,
                compact: true,
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All Pending'),
                  selected: _selectedBucket == null,
                  onSelected: (_) => setState(() => _selectedBucket = null),
                ),
                const SizedBox(width: 8),
                ...[
                  PaymentDueBucket.overdue,
                  PaymentDueBucket.nextWeek,
                  PaymentDueBucket.thisMonth,
                  PaymentDueBucket.nextMonth,
                ].map(
                  (bucket) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(bucket.label),
                      selected: _selectedBucket == bucket,
                      onSelected: (_) => setState(() => _selectedBucket = bucket),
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
                        title: 'Could not load payment dues',
                        subtitle: _error,
                        action: OutlinedButton(
                          onPressed: () => _load(reset: true),
                          child: const Text('Retry'),
                        ),
                      )
                    : PaginatedListView<OrderModel>(
                        items: filtered,
                        hasMore: _hasMore,
                        isLoadingMore: _loadingMore,
                        onRefresh: () => _load(reset: true),
                        onLoadMore: () => _load(reset: false),
                        emptyWidget: const EmptyStateView(
                          icon: Icons.payments_outlined,
                          title: 'No pending payments',
                          subtitle:
                              'When you complete an order with a pending payment due date, it appears here.',
                        ),
                        itemBuilder: (context, order, _) {
                          final bucket = order.paymentDueDate != null
                              ? classifyPaymentDueDate(order.paymentDueDate!)
                              : PaymentDueBucket.later;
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
                                            '${order.orderNumber} • ${order.isDealerOrder ? (order.dealerName ?? 'Dealer') : (order.carpenterName ?? 'Carpenter')}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        StatusBadge.dueBucket(bucket),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    if (order.paymentDueDate != null)
                                      Text(
                                        'Due Date: ${DateFormat('dd MMM yyyy').format(order.paymentDueDate!)}',
                                      ),
                                    if (order.carpenterMobile != null)
                                      Text('Mobile: ${order.carpenterMobile}'),
                                    if (order.paymentNotes != null &&
                                        order.paymentNotes!.isNotEmpty)
                                      Text('Notes: ${order.paymentNotes}'),
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: FilledButton.tonalIcon(
                                        onPressed: () => _markPaid(order),
                                        icon: const Icon(Icons.check),
                                        label: const Text('Mark Paid'),
                                      ),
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
