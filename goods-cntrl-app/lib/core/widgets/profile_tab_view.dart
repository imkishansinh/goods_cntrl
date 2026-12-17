import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/di/injection.dart';
import '../../core/errors/failures.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/business_repository.dart';
import '../../domain/enums/app_enums.dart';
import '../../features/auth/bloc/auth_bloc.dart';
import '../../features/kyc/launcher/kyc_launcher.dart';
import '../../features/notifications/bloc/notification_cubit.dart';
import '../../features/notifications/view/notification_bell_button.dart';
import 'business_qr_dialog.dart';
import 'qr_scanner_page.dart';
import 'status_badge.dart';
import 'user_avatar.dart';

class ProfileTabView extends StatefulWidget {
  const ProfileTabView({super.key});

  @override
  State<ProfileTabView> createState() => _ProfileTabViewState();
}

class _ProfileTabViewState extends State<ProfileTabView> {
  final _authRepo = getIt<AuthRepository>();
  final _businessRepo = getIt<BusinessRepository>();
  final _qrLauncher = getIt<QrScannerLauncher>();
  final _kycLauncher = getIt<KycLauncher>();
  bool _uploadingPhoto = false;
  bool _updatingKycPolicy = false;
  bool _sendingTestNotification = false;

  Future<void> _sendTestNotification(UserType userType) async {
    setState(() => _sendingTestNotification = true);
    try {
      final deepLink = switch (userType) {
        UserType.manufacturer => '/manufacturer/orders',
        UserType.distributor => '/distributor/orders',
        UserType.carpenter => '/carpenter/orders',
        _ => '/notifications',
      };
      final id = await context.read<NotificationCubit>().sendTestNotification(
            deepLink: deepLink,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            id != null
                ? 'Test notification sent! Tap the bell icon to view it.'
                : 'In-App notifications are turned off in your preferences.',
          ),
        ),
      );
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingTestNotification = false);
    }
  }

  Future<void> _updateKycPolicy(String businessId, KycPolicy policy) async {
    setState(() => _updatingKycPolicy = true);
    try {
      await _businessRepo.updateBusinessKycPolicy(
        businessId: businessId,
        policy: policy,
      );
      if (!mounted) return;
      context.read<AuthBloc>().add(const AppAuthCheckRequested());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('KYC requirement updated to ${policy.label}'),
        ),
      );
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingKycPolicy = false);
    }
  }

  Future<void> _uploadPhoto(Uint8List bytes, String ext) async {
    setState(() => _uploadingPhoto = true);
    try {
      final url = await _authRepo.uploadProfilePhoto(
        bytes: bytes,
        fileExtension: ext,
      );
      await _authRepo.updateMyProfilePhoto(url);
      if (!mounted) return;
      context.read<AuthBloc>().add(const AppAuthCheckRequested());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo updated')),
      );
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _removePhoto() async {
    setState(() => _uploadingPhoto = true);
    try {
      await _authRepo.updateMyProfilePhoto(null);
      if (!mounted) return;
      context.read<AuthBloc>().add(const AppAuthCheckRequested());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo removed')),
      );
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _connectAnotherBusiness() async {
    final codeCtrl = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Connect Another Business'),
        content: TextField(
          controller: codeCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: 'Business Invite Code',
            hintText: 'e.g. GC-8F3K2A',
            suffixIcon: IconButton(
              icon: const Icon(Icons.qr_code_scanner),
              onPressed: () async {
                final scanned = await _qrLauncher.launch(ctx);
                if (scanned != null && scanned.isNotEmpty) {
                  codeCtrl.text = scanned;
                }
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(codeCtrl.text.trim()),
            child: const Text('Connect'),
          ),
        ],
      ),
    );
    codeCtrl.dispose();

    if (submitted == null || submitted.isEmpty || !mounted) return;
    try {
      await _businessRepo.connectBusinessByCode(submitted);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Business connection request submitted!')),
      );
      context.read<AuthBloc>().add(const AppAuthCheckRequested());
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final profile = authState.profile;
    final business = authState.primaryBusiness;
    final theme = Theme.of(context);

    if (profile == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final canInviteDownstream = profile.userType == UserType.manufacturer ||
        profile.userType == UserType.distributor;
    final canConnectUpstream = profile.userType == UserType.distributor ||
        profile.userType == UserType.carpenter;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: const [NotificationBellButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  ProfilePhotoPicker(
                    name: profile.fullName,
                    photoUrl: profile.photoUrl,
                    radius: 30,
                    isUploading: _uploadingPhoto,
                    onPhotoPicked: _uploadPhoto,
                    onPhotoRemoved: _removePhoto,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.displayName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          profile.userType.label,
                          style: TextStyle(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (profile.mobile.isNotEmpty) Text(profile.mobile),
                        if (profile.email != null)
                          Text(
                            profile.email!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        if (profile.formattedAddress != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            profile.formattedAddress!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (business != null) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: Text(
                  business.businessName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text('Code: ${business.uniqueCode}'),
                trailing: canInviteDownstream
                    ? IconButton(
                        tooltip: 'Show Invite QR',
                        icon: const Icon(Icons.qr_code_2),
                        onPressed: () {
                          showDialog<void>(
                            context: context,
                            builder: (_) => BusinessQrDialog(
                              businessName: business.businessName,
                              uniqueCode: business.uniqueCode,
                              targetRoleLabel:
                                  profile.userType == UserType.manufacturer
                                      ? 'Distributor'
                                      : 'Carpenter',
                            ),
                          );
                        },
                      )
                    : null,
              ),
            ),
          ],
          if (canConnectUpstream) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.verified_user_outlined, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Aadhaar KYC',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        StatusBadge.kyc(authState.kycContext.kyc?.status),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      authState.kycContext.kyc != null
                          ? 'Aadhaar: ${authState.kycContext.kyc!.maskedAadhaar}'
                          : 'Policy: ${authState.kycContext.effectivePolicy.label}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.tonalIcon(
                        onPressed: () => _kycLauncher.launch(
                          context,
                          KycArgs(
                            policy: authState.kycContext.effectivePolicy,
                            existingKyc: authState.kycContext.kyc,
                          ),
                        ),
                        icon: const Icon(Icons.badge_outlined, size: 18),
                        label: Text(
                          authState.kycContext.kyc == null
                              ? 'Upload Aadhaar KYC'
                              : authState.kycContext.isVerified
                                  ? 'View KYC Status'
                                  : 'Update Aadhaar KYC',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _connectAnotherBusiness,
              icon: const Icon(Icons.add_link),
              label: Text(
                profile.userType == UserType.distributor
                    ? 'Connect Another Manufacturer'
                    : 'Connect Another Distributor',
              ),
            ),
          ],
          if (profile.userType == UserType.manufacturer && business != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.verified_user_outlined, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'KYC Requirement',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      switch (business.kycPolicy) {
                        KycPolicy.disabled =>
                          'Off: Aadhaar KYC is not requested for Distributors & Carpenters.',
                        KycPolicy.optional =>
                          'Optional: Distributors & Carpenters are nudged to upload Aadhaar, but can use all actions without waiting.',
                        KycPolicy.mandatory =>
                          'Mandatory: Distributors & Carpenters must upload Aadhaar and be manually verified by you before performing actions.',
                      },
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<KycPolicy>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                          padding: WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                          ),
                        ),
                        segments: const [
                          ButtonSegment(
                            value: KycPolicy.disabled,
                            label: Text('Off', maxLines: 1, softWrap: false),
                          ),
                          ButtonSegment(
                            value: KycPolicy.optional,
                            label: Text(
                              'Optional',
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ),
                          ButtonSegment(
                            value: KycPolicy.mandatory,
                            label: Text(
                              'Mandatory',
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ),
                        ],
                        selected: {business.kycPolicy},
                        onSelectionChanged: _updatingKycPolicy
                            ? null
                            : (sel) => _updateKycPolicy(business.id, sel.first),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final notifState = context.watch<NotificationCubit>().state;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.notifications_outlined, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Notifications',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('In-App Notifications'),
                        subtitle: const Text(
                          'Show live alerts & updates in your notification inbox',
                        ),
                        value: notifState.preferences.inAppEnabled,
                        onChanged: notifState.updatingPreferences
                            ? null
                            : (val) => context
                                .read<NotificationCubit>()
                                .updatePreferences(inAppEnabled: val),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Push Notifications'),
                        subtitle: const Text(
                          'Receive mobile push alerts when the app is closed',
                        ),
                        value: notifState.preferences.pushEnabled,
                        onChanged: notifState.updatingPreferences
                            ? null
                            : (val) => context
                                .read<NotificationCubit>()
                                .updatePreferences(pushEnabled: val),
                      ),
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: _sendingTestNotification
                              ? null
                              : () => _sendTestNotification(profile.userType),
                          icon: _sendingTestNotification
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.notifications_active_outlined,
                                  size: 18,
                                ),
                          label: const Text('Send Test Notification'),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          FilledButton.tonalIcon(
            onPressed: () =>
                context.read<AuthBloc>().add(const AppAuthSignOutRequested()),
            icon: const Icon(Icons.logout),
            label: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}
