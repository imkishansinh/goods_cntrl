import 'package:equatable/equatable.dart';

class AppNotification extends Equatable {
  const AppNotification({
    required this.id,
    required this.recipientUserId,
    required this.category,
    required this.eventType,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.businessId,
    this.data = const {},
    this.deepLink,
    this.readAt,
  });

  final String id;
  final String recipientUserId;
  final String? businessId;
  final String category;
  final String eventType;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final String? deepLink;
  final bool isRead;
  final DateTime? readAt;
  final DateTime createdAt;

  AppNotification copyWith({
    bool? isRead,
    DateTime? readAt,
  }) {
    return AppNotification(
      id: id,
      recipientUserId: recipientUserId,
      businessId: businessId,
      category: category,
      eventType: eventType,
      title: title,
      body: body,
      data: data,
      deepLink: deepLink,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt,
    );
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    return AppNotification(
      id: json['id'] as String,
      recipientUserId: json['recipient_user_id'] as String? ?? '',
      businessId: json['business_id'] as String?,
      category: json['category'] as String? ?? 'general',
      eventType: json['event_type'] as String? ?? 'general',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      data: rawData is Map<String, dynamic>
          ? rawData
          : rawData is Map
              ? Map<String, dynamic>.from(rawData)
              : const {},
      deepLink: json['deep_link'] as String?,
      isRead: json['is_read'] as bool? ?? false,
      readAt: json['read_at'] != null
          ? DateTime.tryParse(json['read_at'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  @override
  List<Object?> get props => [
        id,
        recipientUserId,
        businessId,
        category,
        eventType,
        title,
        body,
        data,
        deepLink,
        isRead,
        readAt,
        createdAt,
      ];
}

class NotificationPreferences extends Equatable {
  const NotificationPreferences({
    this.pushEnabled = true,
    this.inAppEnabled = true,
    this.categoryPreferences = const {},
  });

  final bool pushEnabled;
  final bool inAppEnabled;
  final Map<String, bool> categoryPreferences;

  bool isCategoryEnabled(String category) =>
      categoryPreferences[category] ?? true;

  NotificationPreferences copyWith({
    bool? pushEnabled,
    bool? inAppEnabled,
    Map<String, bool>? categoryPreferences,
  }) {
    return NotificationPreferences(
      pushEnabled: pushEnabled ?? this.pushEnabled,
      inAppEnabled: inAppEnabled ?? this.inAppEnabled,
      categoryPreferences: categoryPreferences ?? this.categoryPreferences,
    );
  }

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    final rawCats = json['category_preferences'];
    final parsedCats = <String, bool>{};
    if (rawCats is Map) {
      for (final entry in rawCats.entries) {
        if (entry.value is bool) {
          parsedCats[entry.key.toString()] = entry.value as bool;
        }
      }
    }
    return NotificationPreferences(
      pushEnabled: json['push_enabled'] as bool? ?? true,
      inAppEnabled: json['in_app_enabled'] as bool? ?? true,
      categoryPreferences: parsedCats,
    );
  }

  @override
  List<Object?> get props => [pushEnabled, inAppEnabled, categoryPreferences];
}
