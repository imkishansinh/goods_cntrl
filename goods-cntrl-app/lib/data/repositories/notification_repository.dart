import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/pagination/paginated_result.dart';
import '../../domain/models/app_notification.dart';
import '../services/supabase_notification_service.dart';

class NotificationRepository {
  NotificationRepository(this._service);

  final SupabaseNotificationService _service;

  Future<PaginatedResult<AppNotification>> getNotificationsPage({
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchNotificationsPage(
      limit: pageSize + 1,
      offset: page * pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(AppNotification.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<int> getUnreadCount() => _service.fetchUnreadCount();

  Future<bool> markRead(String notificationId) =>
      _service.markRead(notificationId);

  Future<int> markAllRead() => _service.markAllRead();

  Future<NotificationPreferences> getPreferences() async {
    final json = await _service.fetchPreferences();
    return NotificationPreferences.fromJson(json);
  }

  Future<NotificationPreferences> updatePreferences({
    bool? pushEnabled,
    bool? inAppEnabled,
    Map<String, bool>? categoryPreferences,
  }) async {
    final json = await _service.updatePreferences(
      pushEnabled: pushEnabled,
      inAppEnabled: inAppEnabled,
      categoryPreferences: categoryPreferences,
    );
    return NotificationPreferences.fromJson(json);
  }

  Future<String?> registerDeviceToken({
    required String fcmToken,
    required String platform,
    String? deviceName,
    String? appVersion,
  }) =>
      _service.registerDeviceToken(
        fcmToken: fcmToken,
        platform: platform,
        deviceName: deviceName,
        appVersion: appVersion,
      );

  Future<bool> unregisterDeviceToken(String fcmToken) =>
      _service.unregisterDeviceToken(fcmToken);

  Future<String?> sendTestNotification({
    String? title,
    String? body,
    String? deepLink,
  }) =>
      _service.sendTestNotification(
        title: title,
        body: body,
        deepLink: deepLink,
      );

  RealtimeChannel subscribeToUserNotifications({
    required String userId,
    required void Function(AppNotification notification) onInsert,
  }) {
    return _service.subscribeToUserNotifications(
      userId: userId,
      onInsert: (record) => onInsert(AppNotification.fromJson(record)),
    );
  }

  Future<void> unsubscribeChannel(RealtimeChannel channel) =>
      _service.unsubscribeChannel(channel);
}
