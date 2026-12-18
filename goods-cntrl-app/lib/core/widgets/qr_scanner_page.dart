import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../utils/date_buckets.dart';

class QrScannerArgs {
  const QrScannerArgs({
    this.title = 'Scan Invite QR Code',
    this.returnRaw = false,
  });

  final String title;
  final bool returnRaw;
}

class QrScannerLauncher {
  static const routePath = '/scan-qr';

  Future<String?> launch(BuildContext context, {QrScannerArgs? args}) {
    return context.push<String>(routePath, extra: args);
  }
}

class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key, this.args = const QrScannerArgs()});

  final QrScannerArgs args;

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    autoStart: false,
  );
  bool _handled = false;
  String? _cameraError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startCamera();
    });
  }

  Future<void> _startCamera() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    try {
      await _controller.start();
    } catch (e) {
      if (mounted) {
        setState(() => _cameraError = e.toString());
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _enterManually() async {
    final ctrl = TextEditingController();
    final entered = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          widget.args.returnRaw ? 'Enter Reward Token' : 'Enter Invite Code',
        ),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: widget.args.returnRaw ? 'Reward Token or URL' : 'Code',
              hintText: widget.args.returnRaw
                  ? 'e.g. 4F8A9C2E1B7D0A3E6F12'
                  : 'e.g. GC-8F3K2A',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Submit'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (entered != null && entered.isNotEmpty && mounted && !_handled) {
      _handled = true;
      final value =
          widget.args.returnRaw ? entered : extractInviteCode(entered);
      context.pop<String>(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.args.title),
        actions: [
          IconButton(
            tooltip: 'Enter manually',
            onPressed: _enterManually,
            icon: const Icon(Icons.keyboard_alt_outlined),
          ),
        ],
      ),
      body: _cameraError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.no_photography_outlined, size: 52),
                    const SizedBox(height: 12),
                    Text(
                      'Camera unavailable',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _cameraError!,
                      style: Theme.of(context).textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _enterManually,
                      icon: const Icon(Icons.keyboard_alt_outlined),
                      label: Text(
                        widget.args.returnRaw
                            ? 'Enter Reward Token'
                            : 'Enter Code Manually',
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              children: [
                MobileScanner(
                  controller: _controller,
                  errorBuilder: (context, error) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.no_photography_outlined, size: 52),
                          const SizedBox(height: 12),
                          Text(
                            'Camera unavailable (${error.errorCode.name})',
                            style: Theme.of(context).textTheme.titleMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _enterManually,
                            icon: const Icon(Icons.keyboard_alt_outlined),
                            label: Text(
                              widget.args.returnRaw
                                  ? 'Enter Reward Token'
                                  : 'Enter Code Manually',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  onDetect: (capture) {
                    if (_handled) return;
                    for (final barcode in capture.barcodes) {
                      final raw = barcode.rawValue;
                      if (raw != null && raw.trim().isNotEmpty) {
                        _handled = true;
                        final value = widget.args.returnRaw
                            ? raw.trim()
                            : extractInviteCode(raw);
                        context.pop<String>(value);
                        break;
                      }
                    }
                  },
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 32,
                  child: SafeArea(
                    child: FilledButton.tonalIcon(
                      onPressed: _enterManually,
                      icon: const Icon(Icons.keyboard_alt_outlined),
                      label: Text(
                        widget.args.returnRaw
                            ? 'Enter Reward Token Manually'
                            : 'Enter Code Manually',
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
