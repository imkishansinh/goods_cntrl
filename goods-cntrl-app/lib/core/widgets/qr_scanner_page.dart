import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../utils/date_buckets.dart';

class QrScannerLauncher {
  static const routePath = '/scan-qr';

  Future<String?> launch(BuildContext context) {
    return context.push<String>(routePath);
  }
}

class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  bool _handled = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan Invite QR Code')),
      body: MobileScanner(
        onDetect: (capture) {
          if (_handled) return;
          for (final barcode in capture.barcodes) {
            final raw = barcode.rawValue;
            if (raw != null && raw.trim().isNotEmpty) {
              _handled = true;
              final code = extractInviteCode(raw);
              context.pop<String>(code);
              break;
            }
          }
        },
      ),
    );
  }
}
