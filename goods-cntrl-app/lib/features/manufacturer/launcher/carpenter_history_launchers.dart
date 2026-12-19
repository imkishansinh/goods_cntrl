import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class CarpenterOrdersHistoryArgs {
  const CarpenterOrdersHistoryArgs({
    required this.manufacturerBusinessId,
    required this.carpenterUserId,
    required this.carpenterName,
  });

  final String manufacturerBusinessId;
  final String carpenterUserId;
  final String carpenterName;
}

class CarpenterOrdersHistoryLauncher {
  static const routePath = '/manufacturer/network/carpenter-orders';

  Future<void> launch(
    BuildContext context,
    CarpenterOrdersHistoryArgs args,
  ) {
    return context.push<void>(routePath, extra: args);
  }
}

class CarpenterRewardsHistoryArgs {
  const CarpenterRewardsHistoryArgs({
    required this.manufacturerBusinessId,
    required this.carpenterUserId,
    required this.carpenterName,
    this.initialShowRedemptions = false,
  });

  final String manufacturerBusinessId;
  final String carpenterUserId;
  final String carpenterName;
  final bool initialShowRedemptions;
}

class CarpenterRewardsHistoryResult {
  const CarpenterRewardsHistoryResult({required this.changed});

  final bool changed;
}

class CarpenterRewardsHistoryLauncher {
  static const routePath = '/manufacturer/network/carpenter-rewards';

  Future<CarpenterRewardsHistoryResult?> launch(
    BuildContext context,
    CarpenterRewardsHistoryArgs args,
  ) {
    return context.push<CarpenterRewardsHistoryResult>(routePath, extra: args);
  }
}
