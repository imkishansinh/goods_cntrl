import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../domain/enums/app_enums.dart';
import '../../features/auth/bloc/auth_bloc.dart';
import 'user_avatar.dart';

/// Top-left AppBar avatar button that opens the shared `/profile` screen.
/// Shows a subtle status dot when a Distributor or Carpenter has pending
/// mandatory KYC or a rejected KYC submission.
class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({super.key});

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final profile = authState.profile;
    final theme = Theme.of(context);

    final needsKycAttention = profile != null &&
        (profile.userType == UserType.distributor ||
            profile.userType == UserType.carpenter) &&
        !authState.kycContext.isVerified &&
        (authState.kycContext.effectivePolicy == KycPolicy.mandatory ||
            authState.kycContext.kyc?.status == KycStatus.rejected);

    return IconButton(
      tooltip: 'Profile',
      onPressed: () => context.push('/profile'),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          UserAvatar(
            name: profile?.fullName ?? '',
            photoUrl: profile?.photoUrl,
            radius: 16,
            fallbackIcon: Icons.person_outline,
          ),
          if (needsKycAttention)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: theme.colorScheme.error,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 1.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
