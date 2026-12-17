import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class NotificationsLauncher {
  static const routePath = '/notifications';

  Future<void> launch(BuildContext context) {
    return context.push<void>(routePath);
  }
}
