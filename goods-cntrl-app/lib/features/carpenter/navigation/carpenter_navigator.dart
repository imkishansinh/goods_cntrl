import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/order.dart';
import '../../../domain/models/product.dart';
import '../../orders/launcher/order_detail_launcher.dart';
import '../launcher/carpenter_order_launcher.dart';

class CarpenterNavigator {
  CarpenterNavigator(this._orderLauncher, this._orderDetailLauncher);

  final CarpenterOrderLauncher _orderLauncher;
  final OrderDetailLauncher _orderDetailLauncher;

  Future<CarpenterOrderResult?> openCreateOrder(
    BuildContext context, {
    required String carpenterUserId,
    Product? initialProduct,
  }) {
    return _orderLauncher.launch(
      context,
      CarpenterOrderArgs(
        carpenterUserId: carpenterUserId,
        initialProduct: initialProduct,
      ),
    );
  }

  Future<OrderDetailResult?> openOrderDetail(
    BuildContext context, {
    required OrderModel order,
  }) {
    return _orderDetailLauncher.launch(
      context,
      OrderDetailArgs(order: order, viewerRole: UserType.carpenter),
    );
  }

  void openOrdersTab(BuildContext context) {
    context.go('/carpenter/orders');
  }
}
