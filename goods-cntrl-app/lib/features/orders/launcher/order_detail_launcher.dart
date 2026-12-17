import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/order.dart';

class OrderDetailArgs {
  const OrderDetailArgs({
    required this.order,
    required this.viewerRole,
  });

  final OrderModel order;
  final UserType viewerRole;
}

class OrderDetailResult {
  const OrderDetailResult({required this.updated});

  final bool updated;
}

class OrderDetailLauncher {
  static const routePath = '/orders/:orderId';

  static String locationFor(String orderId) => '/orders/$orderId';

  Future<OrderDetailResult?> launch(
    BuildContext context,
    OrderDetailArgs args,
  ) {
    return context.push<OrderDetailResult>(
      locationFor(args.order.id),
      extra: args,
    );
  }
}
