import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/models/business.dart';

class NetworkMemberDetailArgs {
  const NetworkMemberDetailArgs({required this.member});

  final NetworkMemberItem member;
}

class NetworkMemberDetailResult {
  const NetworkMemberDetailResult({required this.changed});

  final bool changed;
}

class NetworkMemberDetailLauncher {
  static const routePath = '/manufacturer/network/member-detail';

  Future<NetworkMemberDetailResult?> launch(
    BuildContext context,
    NetworkMemberDetailArgs args,
  ) {
    return context.push<NetworkMemberDetailResult>(routePath, extra: args);
  }
}
