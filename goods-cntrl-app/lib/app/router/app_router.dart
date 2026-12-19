import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/goods_cntrl_brand.dart';
import '../../core/widgets/profile_tab_view.dart';
import '../../core/widgets/qr_scanner_page.dart';
import '../../domain/enums/app_enums.dart';
import '../../features/auth/bloc/auth_bloc.dart';
import '../../features/auth/view/login_callback_page.dart';
import '../../features/auth/view/sign_in_page.dart';
import '../../features/auth/view/sign_up_page.dart';
import '../../features/carpenter/flow/carpenter_order_flow.dart';
import '../../features/carpenter/launcher/carpenter_order_launcher.dart';
import '../../features/carpenter/view/carpenter_catalog_tab.dart';
import '../../features/carpenter/view/carpenter_orders_tab.dart';
import '../../features/dealer/flow/dealer_order_flow.dart';
import '../../features/dealer/launcher/dealer_order_launcher.dart';
import '../../features/dealer/view/dealer_carpenters_tab.dart';
import '../../features/dealer/view/dealer_orders_tab.dart';
import '../../features/dealer/view/dealer_payments_tab.dart';
import '../../features/dealer/view/dealer_products_tab.dart';
import '../../features/distributor/flow/distributor_order_flow.dart';
import '../../features/distributor/launcher/distributor_order_launcher.dart';
import '../../features/distributor/view/distributor_carpenters_tab.dart';
import '../../features/distributor/view/distributor_orders_tab.dart';
import '../../features/distributor/view/distributor_payments_tab.dart';
import '../../features/distributor/view/distributor_products_tab.dart';
import '../../features/kyc/launcher/kyc_launcher.dart';
import '../../features/kyc/view/kyc_upload_page.dart';
import '../../features/manufacturer/launcher/carpenter_history_launchers.dart';
import '../../features/manufacturer/launcher/manufacturer_config_launcher.dart';
import '../../features/manufacturer/launcher/network_member_detail_launcher.dart';
import '../../features/manufacturer/launcher/product_editor_launcher.dart';
import '../../features/manufacturer/launcher/user_editor_launcher.dart';
import '../../features/manufacturer/view/carpenter_orders_history_page.dart';
import '../../features/manufacturer/view/carpenter_rewards_history_page.dart';
import '../../features/manufacturer/view/manufacturer_config_page.dart';
import '../../features/manufacturer/view/manufacturer_network_tab.dart';
import '../../features/manufacturer/view/manufacturer_orders_tab.dart';
import '../../features/manufacturer/view/manufacturer_payments_tab.dart';
import '../../features/manufacturer/view/manufacturer_products_tab.dart';
import '../../features/manufacturer/view/network_member_detail_page.dart';
import '../../features/manufacturer/view/product_editor_page.dart';
import '../../features/manufacturer/view/user_editor_page.dart';
import '../../features/notifications/launcher/notifications_launcher.dart';
import '../../features/notifications/view/notifications_page.dart';
import '../../features/onboarding/flow/onboarding_flow.dart';
import '../../features/onboarding/launcher/onboarding_launcher.dart';
import '../../features/onboarding/view/invite_connect_page.dart';
import '../../features/onboarding/view/pending_approval_page.dart';
import '../../features/orders/launcher/order_detail_launcher.dart';
import '../../features/orders/view/order_detail_deep_link_page.dart';
import '../../features/orders/view/order_detail_page.dart';
import '../../features/products/view/product_detail_page.dart';
import '../../features/rewards/carpenter/carpenter_rewards_tab.dart';
import '../../features/rewards/carpenter/reward_claim_page.dart';
import '../../features/rewards/manufacturer/manufacturer_rewards_tab.dart';
import 'deep_link_normalizer.dart';

class _GoRouterRefreshStream extends ChangeNotifier {
  _GoRouterRefreshStream(Stream<dynamic> stream) {
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

String _roleHomeFor(UserType? userType) => switch (userType) {
      UserType.manufacturer => '/manufacturer/orders',
      UserType.distributor => '/distributor/orders',
      UserType.dealer => '/dealer/orders',
      UserType.carpenter => '/carpenter/catalog',
      _ => '/manufacturer/orders',
    };

bool _isPreservableDeepLink(String loc) {
  return loc.startsWith('/orders/') ||
      loc.startsWith('/reward/') ||
      loc == KycLauncher.routePath ||
      loc == NotificationsLauncher.routePath ||
      loc == '/profile' ||
      loc.startsWith('/invite/connect/');
}

GoRouter createAppRouter(
  AuthBloc authBloc, {
  String initialLocation = '/splash',
}) {
  String? pendingDeepLink;

  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: _GoRouterRefreshStream(authBloc.stream),
    errorBuilder: (context, state) => _RouteNotFoundPage(
      uri: state.uri.toString(),
    ),
    redirect: (context, state) {
      // 1. Normalize custom schemes (goodscntrl://, goodsctrl://), trailing
      //    slashes, and legacy paths before matching.
      final normalized = DeepLinkNormalizer.normalizeUri(state.uri);
      if (normalized != null) {
        return normalized;
      }

      final loc = state.uri.path;

      // 2. Capture invite deep links (/invite/:code) regardless of auth status.
      if (loc.startsWith('/invite/') && !loc.startsWith('/invite/connect/')) {
        final code = DeepLinkNormalizer.extractInviteCodeFromUri(state.uri);
        if (code != null && code.isNotEmpty) {
          authBloc.add(AppAuthInviteCodeCaptured(code));
        }
      }

      final authState = authBloc.state;

      // 3. Unknown (cold-start auth check in flight)
      if (authState.status == AppAuthStatus.unknown) {
        if (loc == '/login-callback') {
          return null;
        }
        if (_isPreservableDeepLink(loc)) {
          pendingDeepLink = state.uri.toString();
        }
        return loc == '/splash' ? null : '/splash';
      }

      // 4. Unauthenticated
      if (authState.status == AppAuthStatus.unauthenticated) {
        pendingDeepLink = null;
        if (loc == '/sign-in' ||
            loc == '/sign-up' ||
            loc == '/login-callback' ||
            loc == QrScannerLauncher.routePath) {
          return null;
        }
        return '/sign-in';
      }

      // 5. Needs Onboarding
      if (authState.status == AppAuthStatus.needsOnboarding) {
        pendingDeepLink = null;
        if (loc == OnboardingLauncher.routePath ||
            loc == QrScannerLauncher.routePath) {
          return null;
        }
        return OnboardingLauncher.routePath;
      }

      // 6. Pending Approval / Blocked
      if (authState.status == AppAuthStatus.pendingApproval ||
          authState.status == AppAuthStatus.blocked) {
        pendingDeepLink = null;
        return loc == '/pending-approval' ? null : '/pending-approval';
      }

      // 7. Authenticated & active
      final roleHome = _roleHomeFor(authState.profile?.userType);

      // Authenticated user opened `/invite/:code` -> 1-tap connect confirmation
      if (loc.startsWith('/invite/') && !loc.startsWith('/invite/connect/')) {
        final code = DeepLinkNormalizer.extractInviteCodeFromUri(state.uri);
        if (code != null && code.isNotEmpty) {
          return '/invite/connect/$code';
        }
        return roleHome;
      }

      // Cold-start invite link resolved after splash -> route to connect page
      if (loc == '/splash' &&
          authState.pendingInviteCode != null &&
          authState.pendingInviteCode!.isNotEmpty) {
        return '/invite/connect/${authState.pendingInviteCode}';
      }

      // Cold-start deep link (e.g. /orders/:id or /kyc) resolved after splash
      if (loc == '/splash' && pendingDeepLink != null) {
        final target = pendingDeepLink!;
        pendingDeepLink = null;
        return target;
      }

      // Redirect transient/auth routes to role home
      if (loc == '/' ||
          loc == '/splash' ||
          loc == '/login-callback' ||
          loc == '/sign-in' ||
          loc == '/sign-up' ||
          loc == OnboardingLauncher.routePath ||
          loc == '/pending-approval' ||
          loc == '/invite') {
        return roleHome;
      }

      // Guard Manufacturer Rewards tab when admin has not enabled it
      if (loc == '/manufacturer/rewards' &&
          !authState.isRewardProgramAllowed) {
        return '/manufacturer/orders';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const _BrandedSplashPage(),
      ),
      GoRoute(
        path: '/splash',
        builder: (_, _) => const _BrandedSplashPage(),
      ),
      GoRoute(
        path: '/login-callback',
        builder: (_, state) => LoginCallbackPage(callbackUri: state.uri),
      ),
      GoRoute(
        path: '/invite',
        builder: (_, _) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      GoRoute(
        path: '/invite/connect/:code',
        builder: (_, state) => InviteConnectPage(
          inviteCode: (state.pathParameters['code'] ?? '').toUpperCase(),
        ),
      ),
      GoRoute(
        path: '/invite/:code',
        builder: (_, _) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      GoRoute(
        path: '/sign-in',
        builder: (_, _) => const SignInPage(),
      ),
      GoRoute(
        path: '/sign-up',
        builder: (_, state) => SignUpPage(
          initialInviteCode: state.extra as String? ??
              state.uri.queryParameters['invite']?.toUpperCase(),
        ),
      ),
      GoRoute(
        path: OnboardingLauncher.routePath,
        builder: (_, state) => OnboardingFlowPage(
          args: (state.extra as OnboardingArgs?) ??
              OnboardingArgs(
                initialInviteCode:
                    state.uri.queryParameters['invite']?.toUpperCase(),
              ),
        ),
      ),
      GoRoute(
        path: '/pending-approval',
        builder: (_, _) => const PendingApprovalPage(),
      ),
      GoRoute(
        path: QrScannerLauncher.routePath,
        builder: (_, state) => QrScannerPage(
          args: state.extra is QrScannerArgs
              ? state.extra! as QrScannerArgs
              : const QrScannerArgs(),
        ),
      ),

      // Guarded in-app editor/creation flow routes (safe redirect if extra is null)
      GoRoute(
        path: ProductEditorLauncher.routePath,
        redirect: (_, state) => state.extra is ProductEditorArgs
            ? null
            : '/manufacturer/products',
        builder: (_, state) => ProductEditorPage(
          args: state.extra! as ProductEditorArgs,
        ),
      ),
      GoRoute(
        path: ManufacturerConfigLauncher.routePath,
        builder: (_, _) => const ManufacturerConfigPage(),
      ),
      GoRoute(
        path: UserEditorLauncher.routePath,
        redirect: (_, state) =>
            state.extra is UserEditorArgs ? null : '/manufacturer/network',
        builder: (_, state) => UserEditorPage(
          args: state.extra! as UserEditorArgs,
        ),
      ),
      GoRoute(
        path: NetworkMemberDetailLauncher.routePath,
        redirect: (_, state) => state.extra is NetworkMemberDetailArgs
            ? null
            : '/manufacturer/network',
        builder: (_, state) => NetworkMemberDetailPage(
          args: state.extra! as NetworkMemberDetailArgs,
        ),
      ),
      GoRoute(
        path: CarpenterOrdersHistoryLauncher.routePath,
        redirect: (_, state) => state.extra is CarpenterOrdersHistoryArgs
            ? null
            : '/manufacturer/network',
        builder: (_, state) => CarpenterOrdersHistoryPage(
          args: state.extra! as CarpenterOrdersHistoryArgs,
        ),
      ),
      GoRoute(
        path: CarpenterRewardsHistoryLauncher.routePath,
        redirect: (_, state) => state.extra is CarpenterRewardsHistoryArgs
            ? null
            : '/manufacturer/network',
        builder: (_, state) => CarpenterRewardsHistoryPage(
          args: state.extra! as CarpenterRewardsHistoryArgs,
        ),
      ),
      GoRoute(
        path: DistributorOrderLauncher.routePath,
        redirect: (_, state) => state.extra is DistributorOrderArgs
            ? null
            : '/distributor/orders',
        builder: (_, state) => DistributorOrderFlowPage(
          args: state.extra! as DistributorOrderArgs,
        ),
      ),
      GoRoute(
        path: DealerOrderLauncher.routePath,
        redirect: (_, state) =>
            state.extra is DealerOrderArgs ? null : '/dealer/orders',
        builder: (_, state) => DealerOrderFlowPage(
          args: state.extra! as DealerOrderArgs,
        ),
      ),
      GoRoute(
        path: CarpenterOrderLauncher.routePath,
        redirect: (_, state) => state.extra is CarpenterOrderArgs
            ? null
            : '/carpenter/catalog',
        builder: (_, state) => CarpenterOrderFlowPage(
          args: state.extra! as CarpenterOrderArgs,
        ),
      ),

      // Standardized deep-linkable detail routes
      GoRoute(
        path: OrderDetailLauncher.routePath,
        builder: (_, state) {
          final extra = state.extra;
          if (extra is OrderDetailArgs) {
            return OrderDetailPage(args: extra);
          }
          final orderId = state.pathParameters['orderId'] ?? '';
          final role = authBloc.state.profile?.userType ?? UserType.manufacturer;
          return OrderDetailDeepLinkPage(
            orderId: orderId,
            viewerRole: role,
          );
        },
      ),
      GoRoute(
        path: KycLauncher.routePath,
        builder: (_, state) {
          final extra = state.extra;
          if (extra is KycArgs) {
            return KycUploadPage(args: extra);
          }
          final kycContext = authBloc.state.kycContext;
          return KycUploadPage(
            args: KycArgs(
              policy: kycContext.effectivePolicy,
              existingKyc: kycContext.kyc,
            ),
          );
        },
      ),
      GoRoute(
        path: NotificationsLauncher.routePath,
        builder: (_, _) => const NotificationsPage(),
      ),
      GoRoute(
        path: '/profile',
        builder: (_, _) => const ProfileTabView(),
      ),
      GoRoute(
        path: ProductDetailPage.routePath,
        redirect: (_, state) =>
            state.extra is ProductDetailArgs ? null : '/',
        builder: (_, state) => ProductDetailPage(
          args: state.extra! as ProductDetailArgs,
        ),
      ),
      GoRoute(
        path: '/reward',
        builder: (_, _) => const RewardClaimPage(token: ''),
      ),
      GoRoute(
        path: '/reward/:token',
        builder: (_, state) => RewardClaimPage(
          token: state.pathParameters['token'] ?? '',
        ),
      ),

      // Manufacturer Shell
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) {
          final showRewards =
              context.watch<AuthBloc>().state.isRewardProgramAllowed;
          return _RoleNavShell(
            navigationShell: shell,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long),
                label: 'Orders',
              ),
              const NavigationDestination(
                icon: Icon(Icons.payments_outlined),
                selectedIcon: Icon(Icons.payments),
                label: 'Payments',
              ),
              const NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2),
                label: 'Products',
              ),
              const NavigationDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups),
                label: 'Network',
              ),
              if (showRewards)
                const NavigationDestination(
                  icon: Icon(Icons.stars_outlined),
                  selectedIcon: Icon(Icons.stars),
                  label: 'Rewards',
                ),
            ],
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/manufacturer/orders',
                builder: (_, _) => const ManufacturerOrdersTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/manufacturer/payments',
                builder: (_, _) => const ManufacturerPaymentsTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/manufacturer/products',
                builder: (_, _) => const ManufacturerProductsTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/manufacturer/network',
                builder: (_, _) => const ManufacturerNetworkTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/manufacturer/rewards',
                builder: (_, _) => const ManufacturerRewardsTab(),
              ),
            ],
          ),
        ],
      ),

      // Distributor Shell
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _RoleNavShell(
          navigationShell: shell,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Orders',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2),
              label: 'Products',
            ),
            NavigationDestination(
              icon: Icon(Icons.payments_outlined),
              selectedIcon: Icon(Icons.payments),
              label: 'Payments',
            ),
            NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups),
              label: 'Network',
            ),
          ],
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/distributor/orders',
                builder: (_, _) => const DistributorOrdersTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/distributor/products',
                builder: (_, _) => const DistributorProductsTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/distributor/payments',
                builder: (_, _) => const DistributorPaymentsTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/distributor/carpenters',
                builder: (_, _) => const DistributorCarpentersTab(),
              ),
            ],
          ),
        ],
      ),

      // Dealer Shell
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _RoleNavShell(
          navigationShell: shell,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Orders',
            ),
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2),
              label: 'Products',
            ),
            NavigationDestination(
              icon: Icon(Icons.payments_outlined),
              selectedIcon: Icon(Icons.payments),
              label: 'Payments',
            ),
            NavigationDestination(
              icon: Icon(Icons.handyman_outlined),
              selectedIcon: Icon(Icons.handyman),
              label: 'Carpenters',
            ),
          ],
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dealer/orders',
                builder: (_, _) => const DealerOrdersTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dealer/products',
                builder: (_, _) => const DealerProductsTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dealer/payments',
                builder: (_, _) => const DealerPaymentsTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dealer/carpenters',
                builder: (_, _) => const DealerCarpentersTab(),
              ),
            ],
          ),
        ],
      ),

      // Carpenter Shell
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _RoleNavShell(
          navigationShell: shell,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront),
              label: 'Catalog',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Orders',
            ),
            NavigationDestination(
              icon: Icon(Icons.stars_outlined),
              selectedIcon: Icon(Icons.stars),
              label: 'Rewards',
            ),
          ],
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/carpenter/catalog',
                builder: (_, _) => const CarpenterCatalogTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/carpenter/orders',
                builder: (_, _) => const CarpenterOrdersTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/carpenter/rewards',
                builder: (_, _) => const CarpenterRewardsTab(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

class _BrandedSplashPage extends StatelessWidget {
  const _BrandedSplashPage();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                Icons.inventory_2_rounded,
                size: 34,
                color: colorScheme.onPrimary,
              ),
            ),
            const SizedBox(height: 16),
            const GoodsCntrlWordmark(fontSize: 28),
            const SizedBox(height: 24),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteNotFoundPage extends StatelessWidget {
  const _RouteNotFoundPage({required this.uri});

  final String uri;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Link Not Found')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.link_off_rounded,
                  size: 56,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 16),
                Text(
                  'We could not open this link',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  uri,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => context.go('/'),
                  child: const Text('Go to Home'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleNavShell extends StatelessWidget {
  const _RoleNavShell({
    required this.navigationShell,
    required this.destinations,
  });

  final StatefulNavigationShell navigationShell;
  final List<NavigationDestination> destinations;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex < destinations.length
            ? navigationShell.currentIndex
            : 0,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: destinations,
      ),
    );
  }
}
