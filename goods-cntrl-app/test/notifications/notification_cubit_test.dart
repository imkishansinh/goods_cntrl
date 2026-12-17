import 'package:flutter_test/flutter_test.dart';
import 'package:goods_cntrl/core/pagination/paginated_result.dart';
import 'package:goods_cntrl/data/repositories/notification_repository.dart';
import 'package:goods_cntrl/domain/models/app_notification.dart';
import 'package:goods_cntrl/features/notifications/bloc/notification_cubit.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel;

class _FakeRealtimeChannel implements RealtimeChannel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNotificationRepository implements NotificationRepository {
  List<AppNotification> storedItems = [];
  int unreadCount = 0;
  NotificationPreferences prefs = const NotificationPreferences();
  void Function(AppNotification)? realtimeCallback;
  bool unsubscribed = false;

  @override
  Future<PaginatedResult<AppNotification>> getNotificationsPage({
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    return PaginatedResult(
      items: List<AppNotification>.from(storedItems),
      page: page,
      pageSize: pageSize,
      hasMore: false,
    );
  }

  @override
  Future<int> getUnreadCount() async => unreadCount;

  @override
  Future<bool> markRead(String notificationId) async {
    unreadCount = (unreadCount - 1).clamp(0, 999);
    return true;
  }

  @override
  Future<int> markAllRead() async {
    final prev = unreadCount;
    unreadCount = 0;
    return prev;
  }

  @override
  Future<NotificationPreferences> getPreferences() async => prefs;

  @override
  Future<NotificationPreferences> updatePreferences({
    bool? pushEnabled,
    bool? inAppEnabled,
    Map<String, bool>? categoryPreferences,
  }) async {
    prefs = prefs.copyWith(
      pushEnabled: pushEnabled,
      inAppEnabled: inAppEnabled,
      categoryPreferences: categoryPreferences,
    );
    return prefs;
  }

  @override
  RealtimeChannel subscribeToUserNotifications({
    required String userId,
    required void Function(AppNotification notification) onInsert,
  }) {
    realtimeCallback = onInsert;
    return _FakeRealtimeChannel();
  }

  @override
  Future<void> unsubscribeChannel(RealtimeChannel channel) async {
    unsubscribed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppNotification _sampleNotification(
  String id, {
  bool isRead = false,
  String? deepLink = '/orders/order-1',
}) =>
    AppNotification(
      id: id,
      recipientUserId: 'user-1',
      category: 'orders',
      eventType: 'order.created',
      title: 'New Order $id',
      body: 'Order $id was placed.',
      deepLink: deepLink,
      isRead: isRead,
      createdAt: DateTime.utc(2026, 12, 17, 12),
    );

void main() {
  group('AppNotification & NotificationPreferences models', () {
    test('parses AppNotification from Supabase JSON', () {
      final n = AppNotification.fromJson({
        'id': 'notif-1',
        'recipient_user_id': 'user-1',
        'business_id': 'biz-1',
        'category': 'orders',
        'event_type': 'order.created',
        'title': 'Order Placed',
        'body': 'ORD-D-001002 was placed.',
        'data': {'order_id': 'order-1'},
        'deep_link': '/orders/order-1',
        'is_read': false,
        'created_at': '2026-12-17T12:00:00Z',
      });

      expect(n.id, 'notif-1');
      expect(n.category, 'orders');
      expect(n.deepLink, '/orders/order-1');
      expect(n.data['order_id'], 'order-1');
      expect(n.isRead, isFalse);
    });

    test('parses NotificationPreferences from Supabase JSON', () {
      final p = NotificationPreferences.fromJson({
        'push_enabled': false,
        'in_app_enabled': true,
        'category_preferences': {'orders': true, 'kyc': false},
      });

      expect(p.pushEnabled, isFalse);
      expect(p.inAppEnabled, isTrue);
      expect(p.categoryPreferences, {'orders': true, 'kyc': false});
    });
  });

  group('NotificationCubit', () {
    late _FakeNotificationRepository repo;
    late NotificationCubit cubit;

    setUp(() {
      repo = _FakeNotificationRepository();
      cubit = NotificationCubit(repo);
    });

    tearDown(() async {
      await cubit.close();
    });

    test('startForUser loads unread count, preferences, and subscribes to Realtime', () async {
      repo.unreadCount = 3;
      repo.prefs = const NotificationPreferences(pushEnabled: false, inAppEnabled: true);

      await cubit.startForUser('user-1');

      expect(cubit.state.activeUserId, 'user-1');
      expect(cubit.state.unreadCount, 3);
      expect(cubit.state.preferences.pushEnabled, isFalse);
      expect(repo.realtimeCallback, isNotNull);
    });

    test('Realtime insert prepends item and increments unreadCount without duplicates', () async {
      await cubit.startForUser('user-1');

      final incoming = _sampleNotification('n-live-1');
      repo.realtimeCallback!(incoming);
      // Duplicate insert should be ignored
      repo.realtimeCallback!(incoming);

      expect(cubit.state.items.length, 1);
      expect(cubit.state.items.first.id, 'n-live-1');
      expect(cubit.state.unreadCount, 1);
    });

    test('markAsRead and markAllAsRead update state and unreadCount optimistically', () async {
      repo.storedItems = [
        _sampleNotification('n-1'),
        _sampleNotification('n-2'),
      ];
      repo.unreadCount = 2;

      await cubit.startForUser('user-1');
      await cubit.loadInitial();
      expect(cubit.state.unreadCount, 2);

      await cubit.markAsRead('n-1');
      expect(cubit.state.unreadCount, 1);
      expect(cubit.state.items.firstWhere((n) => n.id == 'n-1').isRead, isTrue);

      await cubit.markAllAsRead();
      expect(cubit.state.unreadCount, 0);
      expect(cubit.state.items.every((n) => n.isRead), isTrue);
    });

    test('updatePreferences persists toggles', () async {
      await cubit.startForUser('user-1');
      await cubit.updatePreferences(pushEnabled: false);

      expect(cubit.state.preferences.pushEnabled, isFalse);
      expect(repo.prefs.pushEnabled, isFalse);
    });

    test('toggleCategoryPreference persists per-category push settings', () async {
      await cubit.startForUser('user-1');
      expect(cubit.state.preferences.isCategoryEnabled('orders'), isTrue);

      await cubit.toggleCategoryPreference('orders', false);
      expect(cubit.state.preferences.isCategoryEnabled('orders'), isFalse);
      expect(cubit.state.preferences.isCategoryEnabled('payments'), isTrue);
      expect(repo.prefs.categoryPreferences['orders'], isFalse);

      await cubit.toggleCategoryPreference('orders', true);
      expect(cubit.state.preferences.isCategoryEnabled('orders'), isTrue);
      expect(repo.prefs.categoryPreferences['orders'], isTrue);
    });

    test('stop unsubscribes Realtime channel and resets state cleanly', () async {
      repo.unreadCount = 5;
      await cubit.startForUser('user-1');
      await cubit.stop();

      expect(repo.unsubscribed, isTrue);
      expect(cubit.state.activeUserId, isNull);
      expect(cubit.state.unreadCount, 0);
      expect(cubit.state.items, isEmpty);
    });
  });
}
