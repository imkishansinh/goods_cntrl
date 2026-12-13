import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/models/product.dart';

class CarpenterOrderArgs extends Equatable {
  const CarpenterOrderArgs({
    required this.carpenterUserId,
    this.initialProduct,
  });

  final String carpenterUserId;
  final Product? initialProduct;

  @override
  List<Object?> get props => [carpenterUserId, initialProduct];
}

class CarpenterOrderResult extends Equatable {
  const CarpenterOrderResult({required this.created, this.orderId});

  final bool created;
  final String? orderId;

  @override
  List<Object?> get props => [created, orderId];
}

class CarpenterOrderLauncher {
  static const routePath = '/carpenter/create-order';

  Future<CarpenterOrderResult?> launch(
    BuildContext context,
    CarpenterOrderArgs args,
  ) {
    return context.push<CarpenterOrderResult>(routePath, extra: args);
  }
}
