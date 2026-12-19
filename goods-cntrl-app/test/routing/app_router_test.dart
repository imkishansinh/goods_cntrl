import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:goods_cntrl/app/di/injection.dart';
import 'package:goods_cntrl/app/router/app_router.dart';
import 'package:goods_cntrl/core/widgets/qr_scanner_page.dart';
import 'package:goods_cntrl/data/repositories/auth_repository.dart';
import 'package:goods_cntrl/data/repositories/business_repository.dart';
import 'package:goods_cntrl/data/repositories/kyc_repository.dart';
import 'package:goods_cntrl/data/repositories/order_repository.dart';
import 'package:goods_cntrl/domain/enums/app_enums.dart';
import 'package:goods_cntrl/domain/models/business.dart';
import 'package:goods_cntrl/domain/models/order.dart';
import 'package:goods_cntrl/domain/models/user_profile.dart';
import 'package:goods_cntrl/features/auth/bloc/auth_bloc.dart';
import 'package:goods_cntrl/features/auth/navigation/auth_navigator.dart';
import 'package:goods_cntrl/features/onboarding/launcher/onboarding_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, AuthState, User;

class _FakeAuthRepository implements AuthRepository {
  final _controller = StreamController<AuthState>.broadcast();

  void emitAuthError(Object error) => _controller.addError(error);

  @override
  Stream<AuthState> get onAuthStateChange => _controller.stream;

  @override
  User? get currentUser => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBusinessRepository implements BusinessRepository {
  InviteValidationResult? validationResult;
  String? lastConnectedCode;

  @override
  Future<InviteValidationResult?> validateInviteCode(String code) async =>
      validationResult;

  @override
  Future<String> connectBusinessByCode(String code) async {
    lastConnectedCode = code;
    return 'connected';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeKycRepository implements KycRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOrderRepository implements OrderRepository {
  OrderModel? orderToReturn;
  String? lastRequestedOrderId;
  bool? lastIncludeGuest;

  @override
  Future<OrderModel?> getOrderById(
    String orderId, {
    bool includeGuest = true,
  }) async {
    lastRequestedOrderId = orderId;
    lastIncludeGuest = includeGuest;
    return orderToReturn;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestAuthBloc extends AuthBloc {
  _TestAuthBloc({
    required super.authRepository,
    required super.businessRepository,
    required super.kycRepository,
    AppAuthState initialState = const AppAuthState(),
  }) {
    // ignore: invalid_use_of_visible_for_testing_member
    emit(initialState);
  }

  void setTestState(AppAuthState next) {
    // ignore: invalid_use_of_visible_for_testing_member
    emit(next);
  }
}

UserProfile _profile(UserType type) => UserProfile(
      id: 'user-1',
      firstName: 'Test',
      lastName: 'User',
      gender: GenderType.male,
      mobile: '9999999999',
      email: 'test@goodscntrl.com',
      userType: type,
      userStatus: UserStatus.active,
    );

void main() {
  late _FakeAuthRepository fakeAuthRepo;
  late _FakeBusinessRepository fakeBusinessRepo;
  late _FakeKycRepository fakeKycRepo;
  late _FakeOrderRepository fakeOrderRepo;

  setUp(() async {
    await getIt.reset();
    fakeAuthRepo = _FakeAuthRepository();
    fakeBusinessRepo = _FakeBusinessRepository();
    fakeKycRepo = _FakeKycRepository();
    fakeOrderRepo = _FakeOrderRepository();

    getIt.registerSingleton<AuthRepository>(fakeAuthRepo);
    getIt.registerSingleton<BusinessRepository>(fakeBusinessRepo);
    getIt.registerSingleton<KycRepository>(fakeKycRepo);
    getIt.registerSingleton<OrderRepository>(fakeOrderRepo);
    getIt.registerSingleton<OnboardingLauncher>(OnboardingLauncher());
    getIt.registerSingleton<QrScannerLauncher>(QrScannerLauncher());
    getIt.registerSingleton<AuthNavigator>(
      AuthNavigator(
        getIt<OnboardingLauncher>(),
        getIt<QrScannerLauncher>(),
      ),
    );
  });

  tearDown(() async {
    await getIt.reset();
  });

  Future<GoRouter> pumpRouter(
    WidgetTester tester, {
    required _TestAuthBloc authBloc,
    String initialLocation = '/splash',
  }) async {
    final router = createAppRouter(authBloc, initialLocation: initialLocation);
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: authBloc,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets(
    'unauthenticated invite deep link lands on /sign-in with dismissible invite banner',
    (tester) async {
      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: const AppAuthState(status: AppAuthStatus.unauthenticated),
      );
      addTearDown(authBloc.close);

      final router = await pumpRouter(
        tester,
        authBloc: authBloc,
        initialLocation: '/invite/gc-test01',
      );

      expect(router.routeInformationProvider.value.uri.path, '/sign-in');
      expect(find.text('Invite code detected: GC-TEST01'), findsOneWidget);

      // Dismiss the invite banner
      await tester.tap(find.byTooltip('Dismiss invite code'));
      await tester.pumpAndSettle();

      expect(authBloc.state.pendingInviteCode, isNull);
      expect(find.text('Invite code detected: GC-TEST01'), findsNothing);
    },
  );

  testWidgets(
    'custom scheme goodscntrl://invite/GC-999999 resolves cleanly without 404',
    (tester) async {
      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: const AppAuthState(status: AppAuthStatus.unauthenticated),
      );
      addTearDown(authBloc.close);

      final router = await pumpRouter(
        tester,
        authBloc: authBloc,
        initialLocation: 'goodscntrl://invite/gc-999999',
      );

      expect(router.routeInformationProvider.value.uri.path, '/sign-in');
      expect(find.text('Invite code detected: GC-999999'), findsOneWidget);
    },
  );

  testWidgets(
    'authenticated Distributor opening /invite/:code lands on 1-tap InviteConnectPage',
    (tester) async {
      fakeBusinessRepo.validationResult = const InviteValidationResult(
        businessId: 'mfg-1',
        businessName: 'Acme Plywood',
        businessType: BusinessType.manufacturer,
      );

      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: AppAuthState(
          status: AppAuthStatus.authenticated,
          profile: _profile(UserType.distributor),
        ),
      );
      addTearDown(authBloc.close);

      final router = await pumpRouter(
        tester,
        authBloc: authBloc,
        initialLocation: '/invite/GC-MFG01',
      );

      expect(
        router.routeInformationProvider.value.uri.path,
        '/invite/connect/GC-MFG01',
      );
      expect(find.text('Connect to Acme Plywood?'), findsOneWidget);
      expect(find.text('Connect'), findsOneWidget);
    },
  );

  testWidgets(
    'authenticated Manufacturer opening /invite/:code sees friendly notice instead of crashing',
    (tester) async {
      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: AppAuthState(
          status: AppAuthStatus.authenticated,
          profile: _profile(UserType.manufacturer),
        ),
      );
      addTearDown(authBloc.close);

      await pumpRouter(
        tester,
        authBloc: authBloc,
        initialLocation: '/invite/GC-DIST01',
      );

      expect(find.text('Cannot Use Invite Link'), findsOneWidget);
      expect(find.text('Go to Dashboard'), findsOneWidget);
    },
  );

  testWidgets(
    'cold-start /orders/:orderId deep link is preserved across splash -> authenticated and fetches by ID',
    (tester) async {
      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: const AppAuthState(status: AppAuthStatus.unknown),
      );
      addTearDown(authBloc.close);

      final router = createAppRouter(
        authBloc,
        initialLocation: '/orders/order-uuid-42',
      );
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: authBloc,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();
      expect(router.routeInformationProvider.value.uri.path, '/splash');

      // Auth finishes -> should automatically open /orders/order-uuid-42
      authBloc.setTestState(
        AppAuthState(
          status: AppAuthStatus.authenticated,
          profile: _profile(UserType.distributor),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        router.routeInformationProvider.value.uri.path,
        '/orders/order-uuid-42',
      );
      expect(fakeOrderRepo.lastRequestedOrderId, 'order-uuid-42');
      expect(
        find.text('Order not found or you do not have access to view it.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'unknown deep link renders branded Link Not Found fallback instead of crashing',
    (tester) async {
      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: AppAuthState(
          status: AppAuthStatus.authenticated,
          profile: _profile(UserType.carpenter),
        ),
      );
      addTearDown(authBloc.close);

      await pumpRouter(
        tester,
        authBloc: authBloc,
        initialLocation: '/does-not-exist/123',
      );

      expect(find.text('Link Not Found'), findsOneWidget);
      expect(find.text('Go to Home'), findsOneWidget);
    },
  );

  testWidgets(
    'goodscntrl://login-callback does not 404 while unauthenticated',
    (tester) async {
      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: const AppAuthState(status: AppAuthStatus.unauthenticated),
      );
      addTearDown(authBloc.close);

      final router = createAppRouter(
        authBloc,
        initialLocation: 'goodscntrl://login-callback?code=abc',
      );
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: authBloc,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();

      expect(router.routeInformationProvider.value.uri.path, '/login-callback');
      expect(find.text('Link Not Found'), findsNothing);
      expect(find.text('Verifying your email…'), findsOneWidget);

      // Advance past timeout so no pending timer remains.
      await tester.pump(const Duration(seconds: 11));
      expect(find.text('Could Not Complete Verification'), findsOneWidget);
      expect(find.text('Go to Sign In'), findsOneWidget);
    },
  );

  testWidgets(
    'expired login-callback link shows recovery UI and navigates to /sign-in',
    (tester) async {
      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: const AppAuthState(status: AppAuthStatus.unauthenticated),
      );
      addTearDown(authBloc.close);

      final router = await pumpRouter(
        tester,
        authBloc: authBloc,
        initialLocation:
            'goodscntrl://login-callback#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired',
      );

      expect(router.routeInformationProvider.value.uri.path, '/login-callback');
      expect(
        find.text('Verification Link Expired or Already Used'),
        findsOneWidget,
      );
      expect(find.text('Go to Sign In'), findsOneWidget);

      await tester.tap(find.text('Go to Sign In'));
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, '/sign-in');
    },
  );

  testWidgets(
    'auth stream error during login-callback stops spinner and shows recovery UI',
    (tester) async {
      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: const AppAuthState(status: AppAuthStatus.unauthenticated),
      );
      addTearDown(authBloc.close);

      final router = createAppRouter(
        authBloc,
        initialLocation: 'goodscntrl://login-callback?code=pkce-xyz',
      );
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: authBloc,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();
      expect(find.text('Verifying your email…'), findsOneWidget);

      fakeAuthRepo.emitAuthError(
        const AuthException('Email link is invalid or has expired'),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Verification Link Expired or Already Used'),
        findsOneWidget,
      );
      expect(find.text('Go to Sign In'), findsOneWidget);
    },
  );

  testWidgets(
    'authenticated Dealer opening /invite/:code lands on 1-tap InviteConnectPage for Distributor',
    (tester) async {
      fakeBusinessRepo.validationResult = const InviteValidationResult(
        businessId: 'dist-1',
        businessName: 'Shreeji Distributors',
        businessType: BusinessType.distributor,
      );

      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: AppAuthState(
          status: AppAuthStatus.authenticated,
          profile: _profile(UserType.dealer),
        ),
      );
      addTearDown(authBloc.close);

      final router = await pumpRouter(
        tester,
        authBloc: authBloc,
        initialLocation: '/invite/GC-DIST99',
      );

      expect(
        router.routeInformationProvider.value.uri.path,
        '/invite/connect/GC-DIST99',
      );
      expect(find.text('Connect to Shreeji Distributors?'), findsOneWidget);
    },
  );

  testWidgets(
    'authenticated Dealer opening /orders/:orderId deep link omits guest fields for strict privacy',
    (tester) async {
      final authBloc = _TestAuthBloc(
        authRepository: fakeAuthRepo,
        businessRepository: fakeBusinessRepo,
        kycRepository: fakeKycRepo,
        initialState: AppAuthState(
          status: AppAuthStatus.authenticated,
          profile: _profile(UserType.dealer),
        ),
      );
      addTearDown(authBloc.close);

      final router = await pumpRouter(
        tester,
        authBloc: authBloc,
        initialLocation: '/orders/dealer-order-77',
      );

      expect(
        router.routeInformationProvider.value.uri.path,
        '/orders/dealer-order-77',
      );
      expect(fakeOrderRepo.lastRequestedOrderId, 'dealer-order-77');
      expect(fakeOrderRepo.lastIncludeGuest, isFalse);
    },
  );
}
