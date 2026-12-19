import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/product.dart';

class DealerOrderArgs extends Equatable {
  const DealerOrderArgs({
    required this.dealerBusinessId,
    this.orderType = OrderType.carpenter,
    this.initialProduct,
  });

  final String dealerBusinessId;
  final OrderType orderType;
  final Product? initialProduct;

  @override
  List<Object?> get props => [dealerBusinessId, orderType, initialProduct];
}

class DealerOrderResult extends Equatable {
  const DealerOrderResult({required this.created, this.orderId});

  final bool created;
  final String? orderId;

  @override
  List<Object?> get props => [created, orderId];
}

class DealerOrderLauncher {
  static const routePath = '/dealer/orders/new';

  Future<DealerOrderResult?> launch(
    BuildContext context,
    DealerOrderArgs args,
  ) {
    return context.push<DealerOrderResult>(routePath, extra: args);
  }
}
