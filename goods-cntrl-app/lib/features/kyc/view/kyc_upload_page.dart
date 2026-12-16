import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/status_badge.dart';
import '../../../domain/enums/app_enums.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../launcher/kyc_launcher.dart';
import 'widgets/aadhaar_upload_form.dart';

class KycUploadPage extends StatelessWidget {
  const KycUploadPage({super.key, this.args = const KycArgs()});

  final KycArgs args;

  @override
  Widget build(BuildContext context) {
    final authKyc = context.watch<AuthBloc>().state.kycContext;
    final kyc = authKyc.kyc ?? args.existingKyc;
    final policy = authKyc.effectivePolicy != KycPolicy.disabled
        ? authKyc.effectivePolicy
        : args.policy;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Aadhaar KYC Verification')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (kyc != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Current KYC Status',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        StatusBadge.kyc(kyc.status),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('Aadhaar: ${kyc.maskedAadhaar}'),
                    Text(
                      'Document: ${kyc.documentType.label}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (kyc.status == KycStatus.submitted) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Your Aadhaar has been submitted and is awaiting manual verification by your Manufacturer. You can replace your submission below if needed.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.orange.shade800,
                        ),
                      ),
                    ],
                    if (kyc.status == KycStatus.rejected &&
                        kyc.rejectionReason != null &&
                        kyc.rejectionReason!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Reason: ${kyc.rejectionReason!.trim()}',
                          style: TextStyle(
                            color: colorScheme.onErrorContainer,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ] else ...[
            Text(
              policy == KycPolicy.mandatory
                  ? 'Your Manufacturer requires Aadhaar KYC verification before you can place or manage orders.'
                  : 'Upload your Aadhaar card to keep your profile verified with your Manufacturer.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (kyc?.status == KycStatus.verified)
            Card(
              color: Colors.green.withValues(alpha: 0.08),
              child: const ListTile(
                leading: Icon(Icons.verified_outlined, color: Colors.green),
                title: Text(
                  'Your KYC is verified',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Your Aadhaar details have been manually verified by your Manufacturer.',
                ),
              ),
            )
          else
            AadhaarUploadForm(
              existingKyc: kyc,
              submitLabel: kyc == null ? 'Submit KYC' : 'Re-submit KYC',
              onSubmitted: () {
                context.read<AuthBloc>().add(const AppAuthCheckRequested());
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'KYC submitted! Waiting for Manufacturer verification.',
                    ),
                  ),
                );
                if (context.canPop()) {
                  context.pop(const KycResult(submitted: true));
                }
              },
            ),
        ],
      ),
    );
  }
}
