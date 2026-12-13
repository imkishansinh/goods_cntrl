import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class DistributorOrderArgs extends Equatable {
  const DistributorOrderArgs({required this.distributorBusinessId});

  final String distributorBusinessId;

  @override
  List<Object?> get props => [distributorBusinessId];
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
