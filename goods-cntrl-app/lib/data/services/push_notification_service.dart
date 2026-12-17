import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../firebase_options.dart';
import '../repositories/notification_repository.dart';

/// Top-level background handler required by `firebase_messaging`.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (_) {
    // Ignore if already initialized on the native side.
  }
}

class NotificationTapEvent {
  const NotificationTapEvent({
    this.notificationId,
    this.deepLink,
  });

  final String? notificationId;
  final String? deepLink;
}

class PushNotificationService {
  PushNotificationService(this._repository);

  static const String defaultChannelId = 'goods_cntrl_general';
  static const String defaultChannelName = 'General Notifications';
  static const String defaultChannelDescription =
      'Order updates, network requests, KYC status, and system alerts.';

  final NotificationRepository _repository;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final StreamController<NotificationTapEvent> _tapController =
      StreamController<NotificationTapEvent>.broadcast();

  Stream<NotificationTapEvent> get onNotificationTap => _tapController.stream;

  bool _initialized = false;
  String? _activeUserId;
  String? _currentToken;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  StreamSubscription<String>? _tokenRefreshSub;

  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    _initialized = true;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _onLocalNotificationTapped,
    );

    if (Platform.isAndroid) {
      const channel = AndroidNotificationChannel(
        defaultChannelId,
        defaultChannelName,
        description: defaultChannelDescription,
        importance: Importance.high,
      );
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);
    }

    if (Platform.isIOS) {
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    }

    // Foreground push messages -> display local heads-up notification on Android
    _foregroundSub = FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Background push tapped -> emit deep-link event
    _openedAppSub =
        FirebaseMessaging.onMessageOpenedApp.listen(_handleRemoteMessageTap);

    // Terminated app opened via push tap -> emit deep-link event
    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      _handleRemoteMessageTap(initialMessage);
    }

    // Keep rotated FCM tokens synced for the signed-in user
    // ignore: deprecated_member_use
    _tokenRefreshSub = FirebaseMessaging.instance.onTokenRefresh.listen(
      (newToken) async {
        _currentToken = newToken;
        if (_activeUserId != null) {
          await _registerToken(newToken);
        }
      },
    );
  }

  /// Requests OS notification permission and registers the device's FCM token
  /// with Supabase for [userId]. Safe to call multiple times.
  Future<void> syncTokenForUser(String userId) async {
    if (kIsWeb) return;
    _activeUserId = userId;

    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (Platform.isAndroid) {
        await _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      }

      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        _currentToken = token;
        await _registerToken(token);
      }
    } catch (e) {
      debugPrint('PushNotificationService.syncTokenForUser skipped: $e');
    }
  }

  /// Deactivates the current device token in Supabase on sign-out so shared
  /// devices never receive push alerts for the previous user.
  Future<void> unregisterCurrentDevice() async {
    final token = _currentToken;
    _activeUserId = null;
    if (kIsWeb || token == null || token.isEmpty) return;

    try {
      await _repository.unregisterDeviceToken(token);
    } catch (e) {
      debugPrint('PushNotificationService.unregisterCurrentDevice failed: $e');
    }
  }

  Future<void> _registerToken(String token) async {
    final platform = Platform.isIOS
        ? 'IOS'
        : Platform.isAndroid
            ? 'ANDROID'
            : 'WEB';
    try {
      await _repository.registerDeviceToken(
        fcmToken: token,
        platform: platform,
      );
    } catch (e) {
      debugPrint('PushNotificationService._registerToken failed: $e');
    }
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    final notification = message.notification;
    final title =
        notification?.title ?? message.data['title']?.toString() ?? 'GoodsCntrl';
    final body = notification?.body ?? message.data['body']?.toString() ?? '';

    // On iOS, `setForegroundNotificationPresentationOptions` already shows the banner.
    if (!Platform.isAndroid) return;

    final payload = jsonEncode({
      'notification_id': message.data['notification_id']?.toString(),
      'deep_link': message.data['deep_link']?.toString(),
    });

    await _localNotifications.show(
      id: message.hashCode,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          defaultChannelId,
          defaultChannelName,
          channelDescription: defaultChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: payload,
    );
  }

  void _handleRemoteMessageTap(RemoteMessage message) {
    _tapController.add(
      NotificationTapEvent(
        notificationId: message.data['notification_id']?.toString(),
        deepLink: message.data['deep_link']?.toString(),
      ),
    );
  }

  void _onLocalNotificationTapped(NotificationResponse response) {
    final raw = response.payload;
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      _tapController.add(
        NotificationTapEvent(
          notificationId: decoded['notification_id']?.toString(),
          deepLink: decoded['deep_link']?.toString(),
        ),
      );
    } catch (_) {
      _tapController.add(NotificationTapEvent(deepLink: raw));
    }
  }

  Future<void> dispose() async {
    await _foregroundSub?.cancel();
    await _openedAppSub?.cancel();
    await _tokenRefreshSub?.cancel();
    await _tapController.close();
  }
}
