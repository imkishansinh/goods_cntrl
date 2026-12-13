import 'package:flutter/material.dart';

import '../../../core/widgets/business_qr_dialog.dart';
import '../../../domain/models/business.dart';
import '../launcher/distributor_order_launcher.dart';

class DistributorNavigator {
  DistributorNavigator(this._orderLauncher);

  final DistributorOrderLauncher _orderLauncher;

  Future<DistributorOrderResult?> openCreateOrderForCarpenter(
    BuildContext context, {
    required String distributorBusinessId,
  }) {
    return _orderLauncher.launch(
      context,
      DistributorOrderArgs(distributorBusinessId: distributorBusinessId),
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
