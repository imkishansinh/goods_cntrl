import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/product.dart';

class DistributorOrderArgs extends Equatable {
  const DistributorOrderArgs({
    required this.distributorBusinessId,
    this.orderType = OrderType.carpenter,
    this.initialProduct,
  });

  final String distributorBusinessId;
  final OrderType orderType;
  final Product? initialProduct;

  @override
  List<Object?> get props => [distributorBusinessId, orderType, initialProduct];
}

class DistributorOrderResult extends Equatable {
  const DistributorOrderResult({required this.created, this.orderId});

  final bool created;
  final String? orderId;

  @override
  List<Object?> get props => [created, orderId];
}

class DistributorOrderLauncher {
  static const routePath = '/distributor/create-order';

  Future<DistributorOrderResult?> launch(
    BuildContext context,
    DistributorOrderArgs args,
  ) {
    return context.push<DistributorOrderResult>(routePath, extra: args);
  }
}
