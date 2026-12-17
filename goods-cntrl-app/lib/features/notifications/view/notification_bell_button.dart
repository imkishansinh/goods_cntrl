import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/di/injection.dart';
import '../bloc/notification_cubit.dart';
import '../launcher/notifications_launcher.dart';

/// AppBar bell icon with live unread notification badge.
class NotificationBellButton extends StatelessWidget {
  const NotificationBellButton({super.key});

  @override
  Widget build(BuildContext context) {
    final unreadCount = context.select(
      (NotificationCubit cubit) => cubit.state.unreadCount,
    );

    return IconButton(
      tooltip: 'Notifications',
      onPressed: () => getIt<NotificationsLauncher>().launch(context),
      icon: Badge.count(
        count: unreadCount,
        isLabelVisible: unreadCount > 0,
        maxCount: 99,
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}
