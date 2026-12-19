import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/order.dart';
import '../launcher/order_detail_launcher.dart';
import 'order_detail_page.dart';

/// Resolves `/orders/:orderId` deep links when `state.extra` is not supplied
/// (e.g., opened from an external URL or push notification).
class OrderDetailDeepLinkPage extends StatefulWidget {
  const OrderDetailDeepLinkPage({
    super.key,
    required this.orderId,
    required this.viewerRole,
  });

  final String orderId;
  final UserType viewerRole;

  @override
  State<OrderDetailDeepLinkPage> createState() =>
      _OrderDetailDeepLinkPageState();
}

class _OrderDetailDeepLinkPageState extends State<OrderDetailDeepLinkPage> {
  final _orderRepo = getIt<OrderRepository>();

  OrderModel? _order;
  bool _loading = true;
  String? _error;

  String get _ordersHome => switch (widget.viewerRole) {
        UserType.manufacturer => '/manufacturer/orders',
        UserType.distributor => '/distributor/orders',
        UserType.dealer => '/dealer/orders',
        UserType.carpenter => '/carpenter/orders',
        _ => '/manufacturer/orders',
      };

  @override
  void initState() {
    super.initState();
    _loadOrder();
  }

  Future<void> _loadOrder() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final order = await _orderRepo.getOrderById(
        widget.orderId,
        includeGuest: widget.viewerRole != UserType.distributor &&
            widget.viewerRole != UserType.dealer,
      );
      if (!mounted) return;
      if (order == null) {
        setState(() {
          _error = 'Order not found or you do not have access to view it.';
          _loading = false;
        });
      } else {
        setState(() {
          _order = order;
          _loading = false;
        });
      }
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Unable to load this order. Please check the link.';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_order != null) {
      return OrderDetailPage(
        args: OrderDetailArgs(
          order: _order!,
          viewerRole: widget.viewerRole,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Order Details'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go(_ordersHome);
            }
          },
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _loading
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 56,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _error ?? 'Order not found.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 12,
                      children: [
                        OutlinedButton(
                          onPressed: _loadOrder,
                          child: const Text('Retry'),
                        ),
                        FilledButton(
                          onPressed: () => context.go(_ordersHome),
                          child: const Text('Go to Orders'),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
