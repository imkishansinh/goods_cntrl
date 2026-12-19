import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/business_qr_dialog.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/order.dart';
import '../../../domain/models/product.dart';
import '../../orders/launcher/order_detail_launcher.dart';
import '../launcher/distributor_order_launcher.dart';

class DistributorNavigator {
  DistributorNavigator(this._orderLauncher, this._orderDetailLauncher);

  final DistributorOrderLauncher _orderLauncher;
  final OrderDetailLauncher _orderDetailLauncher;

  Future<DistributorOrderResult?> openCreateOrderForCarpenter(
    BuildContext context, {
    required String distributorBusinessId,
    Product? initialProduct,
  }) {
    return _orderLauncher.launch(
      context,
      DistributorOrderArgs(
        distributorBusinessId: distributorBusinessId,
        orderType: OrderType.carpenter,
        initialProduct: initialProduct,
      ),
    );
  }

  Future<DistributorOrderResult?> openCreateDistributorOrder(
    BuildContext context, {
    required String distributorBusinessId,
    Product? initialProduct,
  }) {
    return _orderLauncher.launch(
      context,
      DistributorOrderArgs(
        distributorBusinessId: distributorBusinessId,
        orderType: OrderType.distributor,
        initialProduct: initialProduct,
      ),
    );
  }

  void openOrdersTab(BuildContext context) {
    context.go('/distributor/orders');
  }

  Future<OrderDetailResult?> openOrderDetail(
    BuildContext context, {
    required OrderModel order,
  }) {
    return _orderDetailLauncher.launch(
      context,
      OrderDetailArgs(order: order, viewerRole: UserType.distributor),
    );
  }

  Future<void> openInviteCarpenterQr(BuildContext context, Business business) {
    return showDialog<void>(
      context: context,
      builder: (_) => BusinessQrDialog(
        businessName: business.businessName,
        uniqueCode: business.uniqueCode,
        targetRoleLabel: 'Dealer / Carpenter',
      ),
    );
  }
}
