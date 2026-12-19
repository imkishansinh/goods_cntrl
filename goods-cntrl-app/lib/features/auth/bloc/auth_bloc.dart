import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, AuthState;

import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/kyc_repository.dart';
import '../../../data/repositories/reward_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/kyc.dart';
import '../../../domain/models/reward.dart';
import '../../../domain/models/user_profile.dart';

enum AppAuthStatus {
  unknown,
  unauthenticated,
  needsOnboarding,
  pendingApproval,
  blocked,
  authenticated,
}

sealed class AppAuthEvent extends Equatable {
  const AppAuthEvent();

  @override
  List<Object?> get props => [];
}

final class AppAuthCheckRequested extends AppAuthEvent {
  const AppAuthCheckRequested();
}

final class AppAuthInviteCodeCaptured extends AppAuthEvent {
  const AppAuthInviteCodeCaptured(this.inviteCode);
  final String inviteCode;

  @override
  List<Object?> get props => [inviteCode];
}

final class AppAuthInviteCodeCleared extends AppAuthEvent {
  const AppAuthInviteCodeCleared();
}

final class AppAuthSignOutRequested extends AppAuthEvent {
  const AppAuthSignOutRequested();
}

final class AppAuthErrorReceived extends AppAuthEvent {
  const AppAuthErrorReceived(this.message);
  final String message;

  @override
  List<Object?> get props => [message];
}

final class AppAuthErrorCleared extends AppAuthEvent {
  const AppAuthErrorCleared();
}

final class AppAuthRewardConfigUpdated extends AppAuthEvent {
  const AppAuthRewardConfigUpdated(this.config);
  final RewardProgramConfig config;

  @override
  List<Object?> get props => [config];
}

class AppAuthState extends Equatable {
  const AppAuthState({
    this.status = AppAuthStatus.unknown,
    this.profile,
    this.userBusinesses = const [],
    this.distributorConnections = const [],
    this.dealerConnections = const [],
    this.kycContext = const KycContext(),
    this.rewardProgramConfig,
    this.pendingInviteCode,
    this.pendingReason,
    this.errorMessage,
  });

  final AppAuthStatus status;
  final UserProfile? profile;
  final List<UserBusiness> userBusinesses;
  final List<ManufacturerDistributorConnection> distributorConnections;
  final List<DistributorDealerConnection> dealerConnections;
  final KycContext kycContext;
  final RewardProgramConfig? rewardProgramConfig;
  final String? pendingInviteCode;
  final String? pendingReason;
  final String? errorMessage;

  bool get _isDownstreamPartner =>
      profile?.userType == UserType.distributor ||
      profile?.userType == UserType.dealer ||
      profile?.userType == UserType.carpenter;

  bool get isKycActionBlocked =>
      _isDownstreamPartner && kycContext.isActionBlocked;

  bool get shouldShowKycNudge =>
      _isDownstreamPartner && kycContext.shouldShowNudge;

  bool get isRewardProgramAllowed =>
      profile?.userType == UserType.manufacturer &&
      rewardProgramConfig?.adminAllowed == true;

  Business? get primaryBusiness {
    for (final ub in userBusinesses) {
      if (ub.accessStatus == AccessStatus.active && ub.business != null) {
        return ub.business;
      }
    }
    return userBusinesses.isNotEmpty ? userBusinesses.first.business : null;
  }

  AppAuthState copyWith({
    AppAuthStatus? status,
    UserProfile? profile,
    List<UserBusiness>? userBusinesses,
    List<ManufacturerDistributorConnection>? distributorConnections,
    List<DistributorDealerConnection>? dealerConnections,
    KycContext? kycContext,
    RewardProgramConfig? rewardProgramConfig,
    String? pendingInviteCode,
    bool clearPendingInviteCode = false,
    String? pendingReason,
    String? errorMessage,
  }) {
    return AppAuthState(
      status: status ?? this.status,
      profile: profile ?? this.profile,
      userBusinesses: userBusinesses ?? this.userBusinesses,
      distributorConnections:
          distributorConnections ?? this.distributorConnections,
      dealerConnections: dealerConnections ?? this.dealerConnections,
      kycContext: kycContext ?? this.kycContext,
      rewardProgramConfig: rewardProgramConfig ?? this.rewardProgramConfig,
      pendingInviteCode: clearPendingInviteCode
          ? null
          : (pendingInviteCode ?? this.pendingInviteCode),
      pendingReason: pendingReason ?? this.pendingReason,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [
        status,
        profile,
        userBusinesses,
        distributorConnections,
        dealerConnections,
        kycContext,
        rewardProgramConfig,
        pendingInviteCode,
        pendingReason,
        errorMessage,
      ];
}

class AuthBloc extends Bloc<AppAuthEvent, AppAuthState> {
  AuthBloc({
    required this._authRepository,
    required this._businessRepository,
    required this._kycRepository,
    this.rewardRepository,
  }) : super(const AppAuthState()) {
    on<AppAuthCheckRequested>(_onCheckRequested);
    on<AppAuthInviteCodeCaptured>(_onInviteCodeCaptured);
    on<AppAuthInviteCodeCleared>(_onInviteCodeCleared);
    on<AppAuthSignOutRequested>(_onSignOutRequested);
    on<AppAuthErrorReceived>(_onErrorReceived);
    on<AppAuthErrorCleared>(_onErrorCleared);
    on<AppAuthRewardConfigUpdated>(_onRewardConfigUpdated);

    _authSub = _authRepository.onAuthStateChange.listen(
      (_) {
        add(const AppAuthCheckRequested());
      },
      onError: (Object error, StackTrace _) {
        final message = error is AuthException
            ? error.message
            : error.toString();
        add(AppAuthErrorReceived(message));
      },
    );
  }

  final AuthRepository _authRepository;
  final BusinessRepository _businessRepository;
  final KycRepository _kycRepository;
  final RewardRepository? rewardRepository;
  StreamSubscription<AuthState>? _authSub;

  Future<void> _onCheckRequested(
    AppAuthCheckRequested event,
    Emitter<AppAuthState> emit,
  ) async {
    final user = _authRepository.currentUser;
    if (user == null) {
      emit(
        AppAuthState(
          status: AppAuthStatus.unauthenticated,
          pendingInviteCode: state.pendingInviteCode,
        ),
      );
      return;
    }

    try {
      final profile = await _authRepository.getProfile(user.id);
      if (profile == null) {
        emit(
          AppAuthState(
            status: AppAuthStatus.needsOnboarding,
            pendingInviteCode: state.pendingInviteCode,
          ),
        );
        return;
      }

      if (profile.userStatus == UserStatus.blocked) {
        emit(
          AppAuthState(
            status: AppAuthStatus.blocked,
            profile: profile,
            pendingInviteCode: state.pendingInviteCode,
            pendingReason: 'Your account has been blocked. Contact support.',
          ),
        );
        return;
      }

      final businesses = await _authRepository.getUserBusinesses(user.id);

      if (profile.userType == UserType.manufacturer) {
        final hasActiveMfg = businesses.any(
          (ub) =>
              ub.accessStatus == AccessStatus.active &&
              ub.business?.status == BusinessStatus.active,
        );
        if (profile.userStatus != UserStatus.active || !hasActiveMfg) {
          emit(
            AppAuthState(
              status: AppAuthStatus.pendingApproval,
              profile: profile,
              userBusinesses: businesses,
              pendingInviteCode: state.pendingInviteCode,
              pendingReason:
                  'Your Manufacturer account is pending GoodsCntrl Admin approval.',
            ),
          );
          return;
        }
      }

      List<ManufacturerDistributorConnection> distConnections = const [];
      if (profile.userType == UserType.distributor) {
        final distBusiness =
            businesses.isNotEmpty ? businesses.first.business : null;
        if (distBusiness != null) {
          distConnections = await _businessRepository
              .getManufacturerConnectionsForDistributor(distBusiness.id);
        }
        final hasActiveConnection =
            distConnections.any((c) => c.status == AccessStatus.active);
        if (!hasActiveConnection) {
          final hasPendingConnection =
              distConnections.any((c) => c.status == AccessStatus.pending);
          final hasBlockedConnection =
              distConnections.any((c) => c.status == AccessStatus.blocked);
          final hasInactiveConnection =
              distConnections.any((c) => c.status == AccessStatus.inactive);

          if (!hasPendingConnection &&
              (hasBlockedConnection || hasInactiveConnection)) {
            emit(
              AppAuthState(
                status: AppAuthStatus.blocked,
                profile: profile,
                userBusinesses: businesses,
                distributorConnections: distConnections,
                pendingInviteCode: state.pendingInviteCode,
                pendingReason: hasBlockedConnection
                    ? 'Your Distributor connection has been blocked by the Manufacturer. Contact your Manufacturer for assistance.'
                    : 'Your Distributor connection is currently inactive. Contact your Manufacturer for assistance.',
              ),
            );
            return;
          }

          emit(
            AppAuthState(
              status: AppAuthStatus.pendingApproval,
              profile: profile,
              userBusinesses: businesses,
              distributorConnections: distConnections,
              pendingInviteCode: state.pendingInviteCode,
              pendingReason:
                  'Your Distributor account is waiting for Manufacturer approval.',
            ),
          );
          return;
        }
      }

      List<DistributorDealerConnection> dealerConns = const [];
      if (profile.userType == UserType.dealer) {
        final dealerBusiness =
            businesses.isNotEmpty ? businesses.first.business : null;
        if (dealerBusiness != null) {
          dealerConns = await _businessRepository
              .getDistributorConnectionsForDealer(dealerBusiness.id);
        }
        final hasActiveConnection =
            dealerConns.any((c) => c.status == AccessStatus.active);
        if (!hasActiveConnection) {
          final hasPendingConnection =
              dealerConns.any((c) => c.status == AccessStatus.pending);
          final hasBlockedConnection =
              dealerConns.any((c) => c.status == AccessStatus.blocked);
          final hasInactiveConnection =
              dealerConns.any((c) => c.status == AccessStatus.inactive);

          if (!hasPendingConnection &&
              (hasBlockedConnection || hasInactiveConnection)) {
            emit(
              AppAuthState(
                status: AppAuthStatus.blocked,
                profile: profile,
                userBusinesses: businesses,
                dealerConnections: dealerConns,
                pendingInviteCode: state.pendingInviteCode,
                pendingReason: hasBlockedConnection
                    ? 'Your Dealer connection has been blocked by the Distributor. Contact your Distributor for assistance.'
                    : 'Your Dealer connection is currently inactive. Contact your Distributor for assistance.',
              ),
            );
            return;
          }

          emit(
            AppAuthState(
              status: AppAuthStatus.pendingApproval,
              profile: profile,
              userBusinesses: businesses,
              dealerConnections: dealerConns,
              pendingInviteCode: state.pendingInviteCode,
              pendingReason:
                  'Your Dealer account is waiting for Distributor approval.',
            ),
          );
          return;
        }
      }

      var kycContext = const KycContext();
      if (profile.userType == UserType.distributor ||
          profile.userType == UserType.dealer ||
          profile.userType == UserType.carpenter) {
        try {
          kycContext = await _kycRepository.getMyKycContext();
        } catch (_) {
          // Keep default context if KYC fetch fails transiently.
        }
      }

      RewardProgramConfig? rewardConfig;
      if (profile.userType == UserType.manufacturer) {
        Business? activeMfgBusiness;
        for (final ub in businesses) {
          if (ub.accessStatus == AccessStatus.active && ub.business != null) {
            activeMfgBusiness = ub.business;
            break;
          }
        }
        if (activeMfgBusiness != null && rewardRepository != null) {
          try {
            rewardConfig = await rewardRepository!
                .getManufacturerConfig(activeMfgBusiness.id);
          } catch (_) {
            // Keep hidden if reward config fetch fails transiently.
          }
        }
      }

      emit(
        AppAuthState(
          status: AppAuthStatus.authenticated,
          profile: profile,
          userBusinesses: businesses,
          distributorConnections: distConnections,
          dealerConnections: dealerConns,
          kycContext: kycContext,
          rewardProgramConfig: rewardConfig,
          pendingInviteCode: state.pendingInviteCode,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          errorMessage: e.toString(),
        ),
      );
    }
  }

  void _onInviteCodeCaptured(
    AppAuthInviteCodeCaptured event,
    Emitter<AppAuthState> emit,
  ) {
    final normalized = event.inviteCode.trim().toUpperCase();
    if (normalized.isEmpty || normalized == state.pendingInviteCode) return;
    emit(state.copyWith(pendingInviteCode: normalized));
  }

  void _onInviteCodeCleared(
    AppAuthInviteCodeCleared event,
    Emitter<AppAuthState> emit,
  ) {
    if (state.pendingInviteCode == null) return;
    emit(state.copyWith(clearPendingInviteCode: true));
  }

  Future<void> _onSignOutRequested(
    AppAuthSignOutRequested event,
    Emitter<AppAuthState> emit,
  ) async {
    await _authRepository.signOut();
    emit(const AppAuthState(status: AppAuthStatus.unauthenticated));
  }

  void _onErrorReceived(
    AppAuthErrorReceived event,
    Emitter<AppAuthState> emit,
  ) {
    emit(
      state.copyWith(
        status: state.status == AppAuthStatus.unknown
            ? AppAuthStatus.unauthenticated
            : state.status,
        errorMessage: event.message,
      ),
    );
  }

  void _onErrorCleared(
    AppAuthErrorCleared event,
    Emitter<AppAuthState> emit,
  ) {
    if (state.errorMessage == null) return;
    emit(state.copyWith());
  }

  void _onRewardConfigUpdated(
    AppAuthRewardConfigUpdated event,
    Emitter<AppAuthState> emit,
  ) {
    emit(state.copyWith(rewardProgramConfig: event.config));
  }

  @override
  Future<void> close() {
    _authSub?.cancel();
    return super.close();
  }
}
