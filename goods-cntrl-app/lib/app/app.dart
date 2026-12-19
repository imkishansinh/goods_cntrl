import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../data/services/push_notification_service.dart';
import '../features/auth/bloc/auth_bloc.dart';
import '../features/notifications/bloc/notification_cubit.dart';
import 'di/injection.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class GoodsCntrlApp extends StatefulWidget {
  const GoodsCntrlApp({super.key});

  @override
  State<GoodsCntrlApp> createState() => _GoodsCntrlAppState();
}

class _GoodsCntrlAppState extends State<GoodsCntrlApp> {
  static const _shellTabRoutes = {
    '/manufacturer/orders',
    '/manufacturer/products',
    '/manufacturer/network',
    '/distributor/orders',
    '/distributor/payments',
    '/distributor/carpenters',
    '/carpenter/catalog',
    '/carpenter/orders',
  };

  late final AuthBloc _authBloc;
  late final NotificationCubit _notificationCubit;
  late final PushNotificationService _pushService;
  late final GoRouter _router;
  StreamSubscription<NotificationTapEvent>? _tapSub;

  @override
  void initState() {
    super.initState();
    _authBloc = getIt<AuthBloc>();
    _notificationCubit = getIt<NotificationCubit>();
    _pushService = getIt<PushNotificationService>();
    _router = createAppRouter(_authBloc);

    _pushService.initialize();
    _tapSub = _pushService.onNotificationTap.listen(_handleNotificationTap);
    _syncNotificationsWithAuth(_authBloc.state);
  }

  void _syncNotificationsWithAuth(AppAuthState authState) {
    final userId = authState.profile?.id;
    if ((authState.status == AppAuthStatus.authenticated ||
            authState.status == AppAuthStatus.pendingApproval) &&
        userId != null) {
      _notificationCubit.startForUser(userId);
      _pushService.syncTokenForUser(userId);
    } else if (authState.status == AppAuthStatus.unauthenticated ||
        authState.status == AppAuthStatus.blocked) {
      _pushService.unregisterCurrentDevice();
      _notificationCubit.stop();
    }
  }

  void _handleNotificationTap(NotificationTapEvent event) {
    final notifId = event.notificationId;
    if (notifId != null && notifId.isNotEmpty) {
      _notificationCubit.markAsRead(notifId);
    }
    final link = event.deepLink?.trim();
    if (link == null || link.isEmpty) return;

    final path = Uri.tryParse(link)?.path ?? link;
    if (_shellTabRoutes.contains(path) || path.startsWith('/invite')) {
      _router.go(link);
    } else {
      _router.push(link);
    }
  }

  @override
  void dispose() {
    _tapSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: _authBloc),
        BlocProvider<NotificationCubit>.value(value: _notificationCubit),
      ],
      child: BlocListener<AuthBloc, AppAuthState>(
        listenWhen: (prev, curr) =>
            prev.status != curr.status || prev.profile?.id != curr.profile?.id,
        listener: (_, state) => _syncNotificationsWithAuth(state),
        child: MaterialApp.router(
          title: 'GoodsCntrl',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          routerConfig: _router,
          builder: (context, child) {
            if (child == null) return const SizedBox.shrink();
            final surface = Theme.of(context).colorScheme.surface;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.dark,
                systemNavigationBarColor: surface,
                systemNavigationBarIconBrightness: Brightness.dark,
              ),
              child: ColoredBox(
                color: surface,
                child: SafeArea(
                  top: false,
                  left: false,
                  right: false,
                  bottom: true,
                  child: child,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
