import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/profile_tab_view.dart';
import '../../core/widgets/qr_scanner_page.dart';
import '../../domain/enums/app_enums.dart';
import '../../features/auth/bloc/auth_bloc.dart';
import '../../features/auth/view/sign_in_page.dart';
import '../../features/auth/view/sign_up_page.dart';
import '../../features/carpenter/flow/carpenter_order_flow.dart';
import '../../features/carpenter/launcher/carpenter_order_launcher.dart';
import '../../features/carpenter/view/carpenter_catalog_tab.dart';
import '../../features/carpenter/view/carpenter_orders_tab.dart';
import '../../features/distributor/flow/distributor_order_flow.dart';
import '../../features/distributor/launcher/distributor_order_launcher.dart';
import '../../features/distributor/view/distributor_carpenters_tab.dart';
import '../../features/distributor/view/distributor_orders_tab.dart';
import '../../features/distributor/view/distributor_payments_tab.dart';
import '../../features/kyc/launcher/kyc_launcher.dart';
import '../../features/kyc/view/kyc_upload_page.dart';
import '../../features/manufacturer/launcher/network_member_detail_launcher.dart';
import '../../features/manufacturer/launcher/product_editor_launcher.dart';
import '../../features/manufacturer/launcher/user_editor_launcher.dart';
import '../../features/manufacturer/view/manufacturer_network_tab.dart';
import '../../features/manufacturer/view/manufacturer_orders_tab.dart';
import '../../features/manufacturer/view/manufacturer_products_tab.dart';
import '../../features/manufacturer/view/network_member_detail_page.dart';
import '../../features/manufacturer/view/product_editor_page.dart';
import '../../features/manufacturer/view/user_editor_page.dart';
import '../../features/onboarding/flow/onboarding_flow.dart';
import '../../features/onboarding/launcher/onboarding_launcher.dart';
import '../../features/onboarding/view/pending_approval_page.dart';
import '../../features/orders/launcher/order_detail_launcher.dart';
import '../../features/orders/view/order_detail_page.dart';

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

GoRouter createAppRouter(AuthBloc authBloc) {
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: _GoRouterRefreshStream(authBloc.stream),
    redirect: (context, state) {
      final loc = state.matchedLocation;

      // Capture invite deep link (/invite/:code)
      if (loc.startsWith('/invite/')) {
        final code = state.pathParameters['code'];
        if (code != null && code.isNotEmpty) {
          authBloc.add(AppAuthInviteCodeCaptured(code.toUpperCase()));
        }
      }

      final authState = authBloc.state;

      if (authState.status == AppAuthStatus.unknown) {
        return loc == '/splash' ? null : '/splash';
      }

      if (authState.status == AppAuthStatus.unauthenticated) {
        if (loc == '/sign-in' || loc == '/sign-up' || loc == QrScannerLauncher.routePath) {
          return null;
        }
        return '/sign-in';
      }

      if (authState.status == AppAuthStatus.needsOnboarding) {
        if (loc == OnboardingLauncher.routePath || loc == QrScannerLauncher.routePath) {
          return null;
        }
        return OnboardingLauncher.routePath;
      }

      if (authState.status == AppAuthStatus.pendingApproval ||
          authState.status == AppAuthStatus.blocked) {
        return loc == '/pending-approval' ? null : '/pending-approval';
      }

      // Authenticated & active -> route to role home if currently on auth/splash/invite routes
      final userType = authState.profile?.userType;
      final roleHome = switch (userType) {
        UserType.manufacturer => '/manufacturer/orders',
        UserType.distributor => '/distributor/orders',
        UserType.carpenter => '/carpenter/catalog',
        _ => '/manufacturer/orders',
      };

      if (loc == '/splash' ||
          loc == '/login-callback' ||
          loc == '/sign-in' ||
          loc == '/sign-up' ||
          loc == OnboardingLauncher.routePath ||
          loc == '/pending-approval' ||
          loc.startsWith('/invite/')) {
        return roleHome;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      GoRoute(
        path: '/login-callback',
        builder: (_, _) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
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
          initialInviteCode: state.extra as String?,
        ),
      ),
      GoRoute(
        path: OnboardingLauncher.routePath,
        builder: (_, state) => OnboardingFlowPage(
          args: (state.extra as OnboardingArgs?) ?? const OnboardingArgs(),
        ),
      ),
      GoRoute(
        path: '/pending-approval',
        builder: (_, _) => const PendingApprovalPage(),
      ),
      GoRoute(
        path: QrScannerLauncher.routePath,
        builder: (_, _) => const QrScannerPage(),
      ),

      // Launcher flow routes
      GoRoute(
        path: ProductEditorLauncher.routePath,
        builder: (_, state) => ProductEditorPage(
          args: state.extra as ProductEditorArgs,
        ),
      ),
      GoRoute(
        path: UserEditorLauncher.routePath,
        builder: (_, state) => UserEditorPage(
          args: state.extra as UserEditorArgs,
        ),
      ),
      GoRoute(
        path: NetworkMemberDetailLauncher.routePath,
        builder: (_, state) => NetworkMemberDetailPage(
          args: state.extra as NetworkMemberDetailArgs,
        ),
      ),
      GoRoute(
        path: DistributorOrderLauncher.routePath,
        builder: (_, state) => DistributorOrderFlowPage(
          args: state.extra as DistributorOrderArgs,
        ),
      ),
      GoRoute(
        path: CarpenterOrderLauncher.routePath,
        builder: (_, state) => CarpenterOrderFlowPage(
          args: state.extra as CarpenterOrderArgs,
        ),
      ),
      GoRoute(
        path: OrderDetailLauncher.routePath,
        builder: (_, state) => OrderDetailPage(
          args: state.extra as OrderDetailArgs,
        ),
      ),
      GoRoute(
        path: KycLauncher.routePath,
        builder: (_, state) => KycUploadPage(
          args: (state.extra as KycArgs?) ?? const KycArgs(),
        ),
      ),

      // Manufacturer Shell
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
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups),
              label: 'Network',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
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
                path: '/manufacturer/profile',
                builder: (_, _) => const ProfileTabView(),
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
              icon: Icon(Icons.payments_outlined),
              selectedIcon: Icon(Icons.payments),
              label: 'Payments',
            ),
            NavigationDestination(
              icon: Icon(Icons.handyman_outlined),
              selectedIcon: Icon(Icons.handyman),
              label: 'Carpenters',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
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
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/distributor/profile',
                builder: (_, _) => const ProfileTabView(),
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
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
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
                path: '/carpenter/profile',
                builder: (_, _) => const ProfileTabView(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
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
        selectedIndex: navigationShell.currentIndex,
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
