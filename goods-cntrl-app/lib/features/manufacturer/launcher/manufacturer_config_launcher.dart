import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

class ManufacturerConfigLauncher {
  const ManufacturerConfigLauncher();

  static const routePath = '/manufacturer/config';

  Future<void> launch(BuildContext context) {
    return context.push<void>(routePath);
  }
}
