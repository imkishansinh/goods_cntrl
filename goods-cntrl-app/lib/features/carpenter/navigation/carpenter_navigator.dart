import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/models/product.dart';
import '../launcher/carpenter_order_launcher.dart';

class CarpenterNavigator {
  CarpenterNavigator(this._orderLauncher);

  final CarpenterOrderLauncher _orderLauncher;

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

  void openOrdersTab(BuildContext context) {
    context.go('/carpenter/orders');
  }
}
