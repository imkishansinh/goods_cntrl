import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/kyc.dart';

class KycArgs {
  const KycArgs({
    this.policy = KycPolicy.optional,
    this.existingKyc,
  });

  final KycPolicy policy;
  final UserKycModel? existingKyc;
}

class KycResult {
  const KycResult({required this.submitted});

  final bool submitted;
}

class KycLauncher {
  static const routePath = '/kyc/upload';

  Future<KycResult?> launch(BuildContext context, [KycArgs args = const KycArgs()]) {
    return context.push<KycResult>(routePath, extra: args);
  }
}
