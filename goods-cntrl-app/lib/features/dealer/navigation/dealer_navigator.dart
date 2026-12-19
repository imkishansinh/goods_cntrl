import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/business_qr_dialog.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/order.dart';
import '../../../domain/models/product.dart';
import '../../orders/launcher/order_detail_launcher.dart';
import '../launcher/dealer_order_launcher.dart';

class DealerNavigator {
  DealerNavigator(this._orderLauncher, this._orderDetailLauncher);

  final DealerOrderLauncher _orderLauncher;
  final OrderDetailLauncher _orderDetailLauncher;

  Future<DealerOrderResult?> openCreateOrderForCarpenter(
    BuildContext context, {
    required String dealerBusinessId,
    Product? initialProduct,
  }) {
    return _orderLauncher.launch(
      context,
      DealerOrderArgs(
        dealerBusinessId: dealerBusinessId,
        orderType: OrderType.carpenter,
        initialProduct: initialProduct,
      ),
    );
  }

  Future<DealerOrderResult?> openCreateDealerOrder(
    BuildContext context, {
    required String dealerBusinessId,
    Product? initialProduct,
  }) {
    return _orderLauncher.launch(
      context,
      DealerOrderArgs(
        dealerBusinessId: dealerBusinessId,
        orderType: OrderType.dealer,
        initialProduct: initialProduct,
      ),
    );
  }

  void openOrdersTab(BuildContext context) {
    context.go('/dealer/orders');
  }

  Future<OrderDetailResult?> openOrderDetail(
    BuildContext context, {
    required OrderModel order,
  }) {
    return _orderDetailLauncher.launch(
      context,
      OrderDetailArgs(order: order, viewerRole: UserType.dealer),
    );
  }

  Future<void> openInviteCarpenterQr(BuildContext context, Business business) {
    return showDialog<void>(
      context: context,
      builder: (_) => BusinessQrDialog(
        businessName: business.businessName,
        uniqueCode: business.uniqueCode,
        targetRoleLabel: 'Carpenter',
      ),
    );
  }
}
