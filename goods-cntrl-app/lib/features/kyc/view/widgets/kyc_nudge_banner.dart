import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/di/injection.dart';
import '../../../../domain/enums/app_enums.dart';
import '../../../auth/bloc/auth_bloc.dart';
import '../../launcher/kyc_launcher.dart';

/// Home screen banner nudging Distributors & Carpenters to complete or check KYC.
/// Dismissible for the current session when KYC policy is Optional.
class KycNudgeBanner extends StatefulWidget {
  const KycNudgeBanner({super.key});

  @override
  State<KycNudgeBanner> createState() => _KycNudgeBannerState();
}

class _KycNudgeBannerState extends State<KycNudgeBanner> {
  static final Set<String> _dismissedUserIds = {};

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    if (!authState.shouldShowKycNudge) return const SizedBox.shrink();

    final kycCtx = authState.kycContext;
    final isMandatory = kycCtx.effectivePolicy == KycPolicy.mandatory;
    final userId = authState.profile?.id ?? '';

    if (!isMandatory && _dismissedUserIds.contains(userId)) {
      return const SizedBox.shrink();
    }

    final kyc = kycCtx.kyc;
    final colorScheme = Theme.of(context).colorScheme;

    late final IconData icon;
    late final Color accentColor;
    late final String title;
    late final String subtitle;
    late final String actionLabel;

    if (kyc?.status == KycStatus.rejected) {
      icon = Icons.error_outline;
      accentColor = colorScheme.error;
      title = 'KYC Rejected — Re-upload Required';
      subtitle = kyc?.rejectionReason?.trim().isNotEmpty == true
          ? kyc!.rejectionReason!.trim()
          : 'Please re-upload a clear Aadhaar document for Manufacturer verification.';
      actionLabel = 'Re-upload KYC';
    } else if (kyc?.status == KycStatus.submitted) {
      icon = Icons.hourglass_top_rounded;
      accentColor = Colors.orange.shade800;
      title = 'KYC Pending Manufacturer Verification';
      subtitle =
          'Your Aadhaar has been submitted. Actions will unlock once your Manufacturer verifies it.';
      actionLabel = 'View Status';
    } else if (isMandatory) {
      icon = Icons.verified_user_outlined;
      accentColor = colorScheme.error;
      title = 'KYC Required to Use Actions';
      subtitle =
          'Upload your Aadhaar card for Manufacturer verification to place or manage orders.';
      actionLabel = 'Complete KYC';
    } else {
      icon = Icons.verified_user_outlined;
      accentColor = colorScheme.primary;
      title = 'Complete Your KYC (Optional)';
      subtitle = 'Upload your Aadhaar card to get verified with your Manufacturer.';
      actionLabel = 'Upload KYC';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accentColor.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: accentColor, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: accentColor,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      if (!isMandatory)
                        InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => setState(
                            () => _dismissedUserIds.add(userId),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.close,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => getIt<KycLauncher>().launch(
                          context,
                          KycArgs(
                            policy: kycCtx.effectivePolicy,
                            existingKyc: kyc,
                          ),
                        ),
                        child: Text(actionLabel),
                      ),
                      if (kyc?.status == KycStatus.submitted) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => context
                              .read<AuthBloc>()
                              .add(const AppAuthCheckRequested()),
                          child: const Text('Refresh Status'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Checks if the user is blocked by Mandatory KYC; if so, shows a prompt and returns false.
Future<bool> ensureKycVerifiedOrPrompt(
  BuildContext context, {
  String actionDescription = 'perform this action',
}) async {
  final authState = context.read<AuthBloc>().state;
  if (!authState.isKycActionBlocked) return true;

  final kycCtx = authState.kycContext;
  final kyc = kycCtx.kyc;
  final isPendingReview = kyc?.status == KycStatus.submitted;
  final isRejected = kyc?.status == KycStatus.rejected;

  final title = isPendingReview
      ? 'KYC Verification Pending'
      : isRejected
          ? 'KYC Re-upload Required'
          : 'KYC Verification Required';

  final message = isPendingReview
      ? 'Your Aadhaar KYC has been submitted and is waiting for manual verification by your Manufacturer. You can $actionDescription once it is verified.'
      : isRejected
          ? 'Your KYC was rejected${kyc?.rejectionReason != null ? ': ${kyc!.rejectionReason}' : ''}. Please re-upload your Aadhaar to $actionDescription.'
          : 'Your Manufacturer requires verified Aadhaar KYC before you can $actionDescription.';

  final action = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop('cancel'),
          child: const Text('Close'),
        ),
        if (isPendingReview)
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('refresh'),
            child: const Text('Refresh Status'),
          )
        else
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('upload'),
            child: Text(isRejected ? 'Re-upload KYC' : 'Complete KYC Now'),
          ),
      ],
    ),
  );

  if (!context.mounted) return false;
  if (action == 'upload') {
    await getIt<KycLauncher>().launch(
      context,
      KycArgs(policy: kycCtx.effectivePolicy, existingKyc: kyc),
    );
  } else if (action == 'refresh') {
    context.read<AuthBloc>().add(const AppAuthCheckRequested());
  }
  return false;
}
