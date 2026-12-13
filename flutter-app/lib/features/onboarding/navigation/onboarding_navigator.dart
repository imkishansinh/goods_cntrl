import 'package:flutter/material.dart';

import '../../../core/widgets/qr_scanner_page.dart';

class OnboardingNavigator {
  OnboardingNavigator(this._qrScannerLauncher);

  final QrScannerLauncher _qrScannerLauncher;

  Future<String?> openQrScanner(BuildContext context) {
    return _qrScannerLauncher.launch(context);
  }
}
