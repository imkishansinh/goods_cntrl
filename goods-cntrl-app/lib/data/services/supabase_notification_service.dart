import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';

class SupabaseNotificationService {
  SupabaseNotificationService(this._client);

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> fetchNotificationsPage({
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final res = await _client.rpc(
        'get_notifications_page',
        params: {'p_limit': limit, 'p_offset': offset},
      );
      return List<Map<String, dynamic>>.from(res as List);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<int> fetchUnreadCount() async {
    try {
      final res = await _client.rpc('get_unread_notification_count');
      return (res as num?)?.toInt() ?? 0;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<bool> markRead(String notificationId) async {
    try {
      final res = await _client.rpc(
        'mark_notification_read',
        params: {'p_notification_id': notificationId},
      );
      return res as bool? ?? false;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<int> markAllRead() async {
    try {
      final res = await _client.rpc('mark_all_notifications_read');
      return (res as num?)?.toInt() ?? 0;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>> fetchPreferences() async {
    try {
      final res = await _client.rpc('get_notification_preferences');
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>> updatePreferences({
    bool? pushEnabled,
    bool? inAppEnabled,
    Map<String, bool>? categoryPreferences,
  }) async {
    try {
      final res = await _client.rpc(
        'update_notification_preferences',
        params: {
          'p_push_enabled': pushEnabled,
          'p_in_app_enabled': inAppEnabled,
          'p_category_preferences': categoryPreferences,
        },
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String?> registerDeviceToken({
    required String fcmToken,
    required String platform,
    String? deviceName,
    String? appVersion,
  }) async {
    try {
      final res = await _client.rpc(
        'register_device_token',
        params: {
          'p_fcm_token': fcmToken,
          'p_platform': platform,
          'p_device_name': deviceName,
          'p_app_version': appVersion,
        },
      );
      return res as String?;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<bool> unregisterDeviceToken(String fcmToken) async {
    try {
      final res = await _client.rpc(
        'unregister_device_token',
        params: {'p_fcm_token': fcmToken},
      );
      return res as bool? ?? false;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String?> sendTestNotification({
    String? title,
    String? body,
    String? deepLink,
  }) async {
    try {
      final res = await _client.rpc(
        'send_test_notification',
        params: {
          'p_title': ?title,
          'p_body': ?body,
          'p_deep_link': ?deepLink,
        },
      );
      return res as String?;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// Subscribes to live INSERT events on `public.notifications` for [userId].
  RealtimeChannel subscribeToUserNotifications({
    required String userId,
    required void Function(Map<String, dynamic> record) onInsert,
  }) {
    final channel = _client.channel('notifications:$userId');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_user_id',
            value: userId,
          ),
          callback: (payload) {
            if (payload.newRecord.isNotEmpty) {
              onInsert(payload.newRecord);
            }
          },
        )
        .subscribe();
    return channel;
  }

  Future<void> unsubscribeChannel(RealtimeChannel channel) async {
    await _client.removeChannel(channel);
  }
}
