import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/qr_scanner_page.dart';
import '../../onboarding/launcher/onboarding_launcher.dart';

class AuthNavigator {
  AuthNavigator(this._onboardingLauncher, this._qrScannerLauncher);

  final OnboardingLauncher _onboardingLauncher;
  final QrScannerLauncher _qrScannerLauncher;

  void openSignUp(BuildContext context, {String? inviteCode}) {
    context.push('/sign-up', extra: inviteCode);
  }

  void openSignIn(BuildContext context) {
    context.go('/sign-in');
  }

  Future<String?> openQrScanner(BuildContext context) {
    return _qrScannerLauncher.launch(context);
  }

  Future<OnboardingResult?> openOnboarding(
    BuildContext context, {
    String? inviteCode,
  }) {
    return _onboardingLauncher.launch(
      context,
      OnboardingArgs(initialInviteCode: inviteCode),
    );
  }
}
