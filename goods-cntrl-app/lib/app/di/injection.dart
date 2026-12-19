import 'package:get_it/get_it.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/widgets/qr_scanner_page.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/business_repository.dart';
import '../../data/repositories/kyc_repository.dart';
import '../../data/repositories/notification_repository.dart';
import '../../data/repositories/order_repository.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/reward_repository.dart';
import '../../data/services/push_notification_service.dart';
import '../../data/services/supabase_auth_service.dart';
import '../../data/services/supabase_business_service.dart';
import '../../data/services/supabase_kyc_service.dart';
import '../../data/services/supabase_notification_service.dart';
import '../../data/services/supabase_order_service.dart';
import '../../data/services/supabase_product_service.dart';
import '../../data/services/supabase_reward_service.dart';
import '../../features/auth/bloc/auth_bloc.dart';
import '../../features/auth/navigation/auth_navigator.dart';
import '../../features/carpenter/launcher/carpenter_order_launcher.dart';
import '../../features/carpenter/navigation/carpenter_navigator.dart';
import '../../features/dealer/launcher/dealer_order_launcher.dart';
import '../../features/dealer/navigation/dealer_navigator.dart';
import '../../features/distributor/launcher/distributor_order_launcher.dart';
import '../../features/distributor/navigation/distributor_navigator.dart';
import '../../features/kyc/launcher/kyc_launcher.dart';
import '../../features/manufacturer/launcher/carpenter_history_launchers.dart';
import '../../features/manufacturer/launcher/manufacturer_config_launcher.dart';
import '../../features/manufacturer/launcher/network_member_detail_launcher.dart';
import '../../features/manufacturer/launcher/product_editor_launcher.dart';
import '../../features/manufacturer/launcher/user_editor_launcher.dart';
import '../../features/manufacturer/navigation/manufacturer_navigator.dart';
import '../../features/notifications/bloc/notification_cubit.dart';
import '../../features/notifications/launcher/notifications_launcher.dart';
import '../../features/onboarding/launcher/onboarding_launcher.dart';
import '../../features/onboarding/navigation/onboarding_navigator.dart';
import '../../features/orders/launcher/order_detail_launcher.dart';

final getIt = GetIt.instance;

void setupDependencies() {
  if (getIt.isRegistered<SupabaseClient>()) return;

  // Core client
  getIt.registerLazySingleton<SupabaseClient>(() => Supabase.instance.client);

  // Services
  getIt.registerLazySingleton<SupabaseAuthService>(
    () => SupabaseAuthService(getIt<SupabaseClient>()),
  );
  getIt.registerLazySingleton<SupabaseBusinessService>(
    () => SupabaseBusinessService(getIt<SupabaseClient>()),
  );
  getIt.registerLazySingleton<SupabaseProductService>(
    () => SupabaseProductService(getIt<SupabaseClient>()),
  );
  getIt.registerLazySingleton<SupabaseOrderService>(
    () => SupabaseOrderService(getIt<SupabaseClient>()),
  );
  getIt.registerLazySingleton<SupabaseKycService>(
    () => SupabaseKycService(getIt<SupabaseClient>()),
  );
  getIt.registerLazySingleton<SupabaseNotificationService>(
    () => SupabaseNotificationService(getIt<SupabaseClient>()),
  );
  getIt.registerLazySingleton<SupabaseRewardService>(
    () => SupabaseRewardService(getIt<SupabaseClient>()),
  );

  // Repositories
  getIt.registerLazySingleton<AuthRepository>(
    () => AuthRepository(getIt<SupabaseAuthService>()),
  );
  getIt.registerLazySingleton<BusinessRepository>(
    () => BusinessRepository(getIt<SupabaseBusinessService>()),
  );
  getIt.registerLazySingleton<ProductRepository>(
    () => ProductRepository(getIt<SupabaseProductService>()),
  );
  getIt.registerLazySingleton<OrderRepository>(
    () => OrderRepository(getIt<SupabaseOrderService>()),
  );
  getIt.registerLazySingleton<KycRepository>(
    () => KycRepository(getIt<SupabaseKycService>()),
  );
  getIt.registerLazySingleton<NotificationRepository>(
    () => NotificationRepository(getIt<SupabaseNotificationService>()),
  );
  getIt.registerLazySingleton<RewardRepository>(
    () => RewardRepository(getIt<SupabaseRewardService>()),
  );

  // Launchers (sole entry points for flows)
  getIt.registerLazySingleton<QrScannerLauncher>(QrScannerLauncher.new);
  getIt.registerLazySingleton<OnboardingLauncher>(OnboardingLauncher.new);
  getIt.registerLazySingleton<ProductEditorLauncher>(ProductEditorLauncher.new);
  getIt.registerLazySingleton<ManufacturerConfigLauncher>(
    ManufacturerConfigLauncher.new,
  );
  getIt.registerLazySingleton<UserEditorLauncher>(UserEditorLauncher.new);
  getIt.registerLazySingleton<NetworkMemberDetailLauncher>(
    NetworkMemberDetailLauncher.new,
  );
  getIt.registerLazySingleton<CarpenterOrdersHistoryLauncher>(
    CarpenterOrdersHistoryLauncher.new,
  );
  getIt.registerLazySingleton<CarpenterRewardsHistoryLauncher>(
    CarpenterRewardsHistoryLauncher.new,
  );
  getIt.registerLazySingleton<DistributorOrderLauncher>(
    DistributorOrderLauncher.new,
  );
  getIt.registerLazySingleton<DealerOrderLauncher>(DealerOrderLauncher.new);
  getIt.registerLazySingleton<CarpenterOrderLauncher>(CarpenterOrderLauncher.new);
  getIt.registerLazySingleton<OrderDetailLauncher>(OrderDetailLauncher.new);
  getIt.registerLazySingleton<KycLauncher>(KycLauncher.new);
  getIt.registerLazySingleton<NotificationsLauncher>(NotificationsLauncher.new);

  // Feature Navigators
  getIt.registerLazySingleton<AuthNavigator>(
    () => AuthNavigator(
      getIt<OnboardingLauncher>(),
      getIt<QrScannerLauncher>(),
    ),
  );
  getIt.registerLazySingleton<OnboardingNavigator>(
    () => OnboardingNavigator(getIt<QrScannerLauncher>()),
  );
  getIt.registerLazySingleton<ManufacturerNavigator>(
    () => ManufacturerNavigator(
      getIt<ProductEditorLauncher>(),
      getIt<UserEditorLauncher>(),
      getIt<NetworkMemberDetailLauncher>(),
      getIt<OrderDetailLauncher>(),
      getIt<CarpenterOrdersHistoryLauncher>(),
      getIt<CarpenterRewardsHistoryLauncher>(),
    ),
  );
  getIt.registerLazySingleton<DistributorNavigator>(
    () => DistributorNavigator(
      getIt<DistributorOrderLauncher>(),
      getIt<OrderDetailLauncher>(),
    ),
  );
  getIt.registerLazySingleton<DealerNavigator>(
    () => DealerNavigator(
      getIt<DealerOrderLauncher>(),
      getIt<OrderDetailLauncher>(),
    ),
  );
  getIt.registerLazySingleton<CarpenterNavigator>(
    () => CarpenterNavigator(
      getIt<CarpenterOrderLauncher>(),
      getIt<OrderDetailLauncher>(),
    ),
  );

  // Global AuthBloc
  getIt.registerLazySingleton<AuthBloc>(
    () => AuthBloc(
      authRepository: getIt<AuthRepository>(),
      businessRepository: getIt<BusinessRepository>(),
      kycRepository: getIt<KycRepository>(),
      rewardRepository: getIt<RewardRepository>(),
    )..add(const AppAuthCheckRequested()),
  );

  // Global NotificationCubit
  getIt.registerLazySingleton<NotificationCubit>(
    () => NotificationCubit(getIt<NotificationRepository>()),
  );

  // Push Notification Service (FCM + Local Notifications)
  getIt.registerLazySingleton<PushNotificationService>(
    () => PushNotificationService(getIt<NotificationRepository>()),
  );
}
