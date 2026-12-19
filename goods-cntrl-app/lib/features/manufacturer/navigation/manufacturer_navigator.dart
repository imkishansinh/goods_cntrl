import 'package:flutter/material.dart';

import '../../../core/widgets/business_qr_dialog.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/order.dart';
import '../../../domain/models/product.dart';
import '../../../domain/models/user_profile.dart';
import '../../orders/launcher/order_detail_launcher.dart';
import '../launcher/carpenter_history_launchers.dart';
import '../launcher/network_member_detail_launcher.dart';
import '../launcher/product_editor_launcher.dart';
import '../launcher/user_editor_launcher.dart';

class ManufacturerNavigator {
  ManufacturerNavigator(
    this._productEditorLauncher,
    this._userEditorLauncher,
    this._memberDetailLauncher,
    this._orderDetailLauncher,
    this._carpenterOrdersHistoryLauncher,
    this._carpenterRewardsHistoryLauncher,
  );

  final ProductEditorLauncher _productEditorLauncher;
  final UserEditorLauncher _userEditorLauncher;
  final NetworkMemberDetailLauncher _memberDetailLauncher;
  final OrderDetailLauncher _orderDetailLauncher;
  final CarpenterOrdersHistoryLauncher _carpenterOrdersHistoryLauncher;
  final CarpenterRewardsHistoryLauncher _carpenterRewardsHistoryLauncher;

  Future<ProductEditorResult?> openProductEditor(
    BuildContext context, {
    required String manufacturerBusinessId,
    Product? existingProduct,
  }) {
    return _productEditorLauncher.launch(
      context,
      ProductEditorArgs(
        manufacturerBusinessId: manufacturerBusinessId,
        existingProduct: existingProduct,
      ),
    );
  }

  Future<UserEditorResult?> openUserEditor(
    BuildContext context, {
    required UserProfile profile,
  }) {
    return _userEditorLauncher.launch(
      context,
      UserEditorArgs(profile: profile),
    );
  }

  Future<NetworkMemberDetailResult?> openMemberDetail(
    BuildContext context, {
    required NetworkMemberItem member,
  }) {
    return _memberDetailLauncher.launch(
      context,
      NetworkMemberDetailArgs(member: member),
    );
  }

  Future<OrderDetailResult?> openOrderDetail(
    BuildContext context, {
    required OrderModel order,
  }) {
    return _orderDetailLauncher.launch(
      context,
      OrderDetailArgs(order: order, viewerRole: UserType.manufacturer),
    );
  }

  Future<void> openCarpenterOrdersHistory(
    BuildContext context, {
    required String manufacturerBusinessId,
    required String carpenterUserId,
    required String carpenterName,
  }) {
    return _carpenterOrdersHistoryLauncher.launch(
      context,
      CarpenterOrdersHistoryArgs(
        manufacturerBusinessId: manufacturerBusinessId,
        carpenterUserId: carpenterUserId,
        carpenterName: carpenterName,
      ),
    );
  }

  Future<CarpenterRewardsHistoryResult?> openCarpenterRewardsHistory(
    BuildContext context, {
    required String manufacturerBusinessId,
    required String carpenterUserId,
    required String carpenterName,
    bool initialShowRedemptions = false,
  }) {
    return _carpenterRewardsHistoryLauncher.launch(
      context,
      CarpenterRewardsHistoryArgs(
        manufacturerBusinessId: manufacturerBusinessId,
        carpenterUserId: carpenterUserId,
        carpenterName: carpenterName,
        initialShowRedemptions: initialShowRedemptions,
      ),
    );
  }

  Future<void> openInviteDistributorQr(BuildContext context, Business business) {
    return showDialog<void>(
      context: context,
      builder: (_) => BusinessQrDialog(
        businessName: business.businessName,
        uniqueCode: business.uniqueCode,
        targetRoleLabel: 'Distributor',
      ),
    );
  }
}
