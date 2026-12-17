import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel;

import '../../../core/errors/failures.dart';
import '../../../core/pagination/paginated_result.dart';
import '../../../data/repositories/notification_repository.dart';
import '../../../domain/models/app_notification.dart';

class NotificationState extends Equatable {
  const NotificationState({
    this.activeUserId,
    this.items = const [],
    this.unreadCount = 0,
    this.hasMore = false,
    this.currentPage = 0,
    this.loading = false,
    this.loadingMore = false,
    this.preferences = const NotificationPreferences(),
    this.updatingPreferences = false,
    this.errorMessage,
  });

  final String? activeUserId;
  final List<AppNotification> items;
  final int unreadCount;
  final bool hasMore;
  final int currentPage;
  final bool loading;
  final bool loadingMore;
  final NotificationPreferences preferences;
  final bool updatingPreferences;
  final String? errorMessage;

  NotificationState copyWith({
    String? activeUserId,
    bool clearActiveUserId = false,
    List<AppNotification>? items,
    int? unreadCount,
    bool? hasMore,
    int? currentPage,
    bool? loading,
    bool? loadingMore,
    NotificationPreferences? preferences,
    bool? updatingPreferences,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NotificationState(
      activeUserId:
          clearActiveUserId ? null : (activeUserId ?? this.activeUserId),
      items: items ?? this.items,
      unreadCount: unreadCount ?? this.unreadCount,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      preferences: preferences ?? this.preferences,
      updatingPreferences: updatingPreferences ?? this.updatingPreferences,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        activeUserId,
        items,
        unreadCount,
        hasMore,
        currentPage,
        loading,
        loadingMore,
        preferences,
        updatingPreferences,
        errorMessage,
      ];
}

class NotificationCubit extends Cubit<NotificationState> {
  NotificationCubit(this._repository) : super(const NotificationState());

  final NotificationRepository _repository;
  RealtimeChannel? _channel;

  /// Binds the cubit to [userId], fetches unread count & preferences, and
  /// subscribes to live Realtime inserts. Idempotent for the same [userId].
  Future<void> startForUser(String userId) async {
    if (state.activeUserId == userId && _channel != null) return;

    await stop();
    emit(state.copyWith(activeUserId: userId, clearError: true));

    _channel = _repository.subscribeToUserNotifications(
      userId: userId,
      onInsert: onRealtimeInsert,
    );

    await Future.wait([
      refreshUnreadCount(),
      loadPreferences(),
    ]);
  }

  /// Unsubscribes from Realtime and resets state cleanly on sign-out.
  Future<void> stop() async {
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      try {
        await _repository.unsubscribeChannel(ch);
      } catch (_) {
        // Ignore cleanup errors during sign-out.
      }
    }
    emit(const NotificationState());
  }

  /// Handles a newly inserted notification received over Supabase Realtime.
  void onRealtimeInsert(AppNotification notification) {
    if (state.items.any((n) => n.id == notification.id)) return;
    emit(
      state.copyWith(
        items: [notification, ...state.items],
        unreadCount: notification.isRead
            ? state.unreadCount
            : state.unreadCount + 1,
      ),
    );
  }

  Future<void> refreshUnreadCount() async {
    if (state.activeUserId == null) return;
    try {
      final count = await _repository.getUnreadCount();
      if (!isClosed) {
        emit(state.copyWith(unreadCount: count));
      }
    } catch (_) {
      // Keep current unread count on transient errors.
    }
  }

  Future<void> loadInitial() async {
    if (state.activeUserId == null) return;
    emit(state.copyWith(loading: true, clearError: true));
    try {
      final results = await Future.wait<dynamic>([
        _repository.getNotificationsPage(
          page: 0,
          pageSize: PaginatedResult.defaultPageSize,
        ),
        _repository.getUnreadCount(),
      ]);
      final pageResult = results[0] as PaginatedResult<AppNotification>;
      final unread = results[1] as int;
      if (!isClosed) {
        emit(
          state.copyWith(
            items: pageResult.items,
            unreadCount: unread,
            hasMore: pageResult.hasMore,
            currentPage: 0,
            loading: false,
          ),
        );
      }
    } on AppFailure catch (e) {
      if (!isClosed) {
        emit(state.copyWith(loading: false, errorMessage: e.message));
      }
    } catch (e) {
      if (!isClosed) {
        emit(state.copyWith(loading: false, errorMessage: e.toString()));
      }
    }
  }

  Future<void> loadMore() async {
    if (state.loadingMore || !state.hasMore || state.activeUserId == null) {
      return;
    }
    emit(state.copyWith(loadingMore: true));
    try {
      final nextPage = state.currentPage + 1;
      final pageResult = await _repository.getNotificationsPage(
        page: nextPage,
        pageSize: PaginatedResult.defaultPageSize,
      );
      if (!isClosed) {
        final existingIds = state.items.map((e) => e.id).toSet();
        final merged = [
          ...state.items,
          ...pageResult.items.where((e) => !existingIds.contains(e.id)),
        ];
        emit(
          state.copyWith(
            items: merged,
            hasMore: pageResult.hasMore,
            currentPage: nextPage,
            loadingMore: false,
          ),
        );
      }
    } catch (_) {
      if (!isClosed) {
        emit(state.copyWith(loadingMore: false));
      }
    }
  }

  Future<void> markAsRead(String notificationId) async {
    final idx = state.items.indexWhere((n) => n.id == notificationId);
    final wasUnread = idx != -1 && !state.items[idx].isRead;

    if (wasUnread) {
      final updated = List<AppNotification>.from(state.items);
      updated[idx] = updated[idx].copyWith(isRead: true, readAt: DateTime.now());
      emit(
        state.copyWith(
          items: updated,
          unreadCount: (state.unreadCount - 1).clamp(0, 999999),
        ),
      );
    }

    try {
      await _repository.markRead(notificationId);
    } catch (_) {
      await refreshUnreadCount();
    }
  }

  Future<void> markAllAsRead() async {
    if (state.unreadCount == 0 && state.items.every((n) => n.isRead)) return;
    final now = DateTime.now();
    final updated = state.items
        .map((n) => n.isRead ? n : n.copyWith(isRead: true, readAt: now))
        .toList();
    emit(state.copyWith(items: updated, unreadCount: 0));
    try {
      await _repository.markAllRead();
    } catch (_) {
      await loadInitial();
    }
  }

  Future<void> loadPreferences() async {
    if (state.activeUserId == null) return;
    try {
      final prefs = await _repository.getPreferences();
      if (!isClosed) {
        emit(state.copyWith(preferences: prefs));
      }
    } catch (_) {
      // Keep default preferences on transient error.
    }
  }

  Future<void> updatePreferences({
    bool? pushEnabled,
    bool? inAppEnabled,
    Map<String, bool>? categoryPreferences,
  }) async {
    if (state.activeUserId == null) return;
    final optimistic = state.preferences.copyWith(
      pushEnabled: pushEnabled,
      inAppEnabled: inAppEnabled,
      categoryPreferences: categoryPreferences,
    );
    emit(
      state.copyWith(
        preferences: optimistic,
        updatingPreferences: true,
        clearError: true,
      ),
    );
    try {
      final saved = await _repository.updatePreferences(
        pushEnabled: pushEnabled,
        inAppEnabled: inAppEnabled,
        categoryPreferences: categoryPreferences,
      );
      if (!isClosed) {
        emit(
          state.copyWith(
            preferences: saved,
            updatingPreferences: false,
          ),
        );
      }
    } on AppFailure catch (e) {
      if (!isClosed) {
        emit(
          state.copyWith(
            updatingPreferences: false,
            errorMessage: e.message,
          ),
        );
      }
      await loadPreferences();
    }
  }

  Future<void> toggleCategoryPreference(String category, bool enabled) async {
    final updated = Map<String, bool>.from(
      state.preferences.categoryPreferences,
    )..[category] = enabled;
    await updatePreferences(categoryPreferences: updated);
  }

  Future<String?> sendTestNotification({
    String? title,
    String? body,
    String? deepLink,
  }) async {
    return _repository.sendTestNotification(
      title: title,
      body: body,
      deepLink: deepLink,
    );
  }

  @override
  Future<void> close() async {
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      try {
        await _repository.unsubscribeChannel(ch);
      } catch (_) {}
    }
    return super.close();
  }
}
