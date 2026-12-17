import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/empty_state_view.dart';
import '../../../domain/models/app_notification.dart';
import '../bloc/notification_cubit.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    context.read<NotificationCubit>().loadInitial();
  }

  @override
  void dispose() {
    _scrollCtrl
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      context.read<NotificationCubit>().loadMore();
    }
  }

  static const _shellTabRoutes = {
    '/manufacturer/orders',
    '/manufacturer/products',
    '/manufacturer/network',
    '/manufacturer/profile',
    '/distributor/orders',
    '/distributor/payments',
    '/distributor/carpenters',
    '/distributor/profile',
    '/carpenter/catalog',
    '/carpenter/orders',
    '/carpenter/profile',
  };

  Future<void> _onTapNotification(AppNotification item) async {
    if (!item.isRead) {
      await context.read<NotificationCubit>().markAsRead(item.id);
    }
    if (!mounted) return;
    final link = item.deepLink?.trim();
    if (link == null || link.isEmpty || link == '/notifications') return;

    final path = Uri.tryParse(link)?.path ?? link;
    if (_shellTabRoutes.contains(path) || path.startsWith('/invite')) {
      context.go(link);
    } else {
      context.push(link);
    }
  }

  IconData _iconForCategory(String category) => switch (category.toLowerCase()) {
        'orders' => Icons.receipt_long_outlined,
        'payments' => Icons.payments_outlined,
        'kyc' => Icons.verified_user_outlined,
        'network' => Icons.groups_outlined,
        'system' => Icons.notifications_active_outlined,
        _ => Icons.notifications_outlined,
      };

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final diff = DateTime.now().difference(local);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('dd MMM yyyy').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NotificationCubit>().state;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (state.unreadCount > 0)
            TextButton(
              onPressed: () =>
                  context.read<NotificationCubit>().markAllAsRead(),
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<NotificationCubit>().loadInitial(),
        child: state.loading && state.items.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : state.items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SizedBox(
                        height: MediaQuery.sizeOf(context).height * 0.65,
                        child: EmptyStateView(
                          icon: Icons.notifications_none_rounded,
                          title: 'No notifications yet',
                          subtitle: state.errorMessage ??
                              'Updates on your orders, network, and account will appear here.',
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    controller: _scrollCtrl,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount:
                        state.items.length + (state.loadingMore ? 1 : 0),
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      if (index >= state.items.length) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }

                      final item = state.items[index];
                      final isUnread = !item.isRead;

                      return ListTile(
                        tileColor: isUnread
                            ? theme.colorScheme.primaryContainer
                                .withValues(alpha: 0.22)
                            : null,
                        leading: CircleAvatar(
                          backgroundColor: isUnread
                              ? theme.colorScheme.primaryContainer
                              : theme.colorScheme.surfaceContainerHighest,
                          child: Icon(
                            _iconForCategory(item.category),
                            color: isUnread
                                ? theme.colorScheme.onPrimaryContainer
                                : theme.colorScheme.onSurfaceVariant,
                            size: 20,
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: isUnread
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            if (isUnread)
                              Container(
                                width: 8,
                                height: 8,
                                margin: const EdgeInsets.only(left: 8),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 2),
                            Text(item.body),
                            const SizedBox(height: 4),
                            Text(
                              _formatTimestamp(item.createdAt),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        trailing: item.deepLink != null
                            ? const Icon(Icons.chevron_right, size: 18)
                            : null,
                        onTap: () => _onTapNotification(item),
                      );
                    },
                  ),
      ),
    );
  }
}
