import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/utils/text_input_rules.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/kyc_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/kyc.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../launcher/network_member_detail_launcher.dart';
import '../navigation/manufacturer_navigator.dart';

class NetworkMemberDetailPage extends StatefulWidget {
  const NetworkMemberDetailPage({super.key, required this.args});

  final NetworkMemberDetailArgs args;

  @override
  State<NetworkMemberDetailPage> createState() =>
      _NetworkMemberDetailPageState();
}

class _NetworkMemberDetailPageState extends State<NetworkMemberDetailPage> {
  final _businessRepo = getIt<BusinessRepository>();
  final _authRepo = getIt<AuthRepository>();
  final _kycRepo = getIt<KycRepository>();
  final _navigator = getIt<ManufacturerNavigator>();

  late NetworkMemberItem _member;
  bool _changed = false;
  bool _updatingStatus = false;

  UserKycModel? _kyc;
  bool _loadingKyc = true;
  bool _reviewingKyc = false;
  bool _showFullAadhaar = false;
  String? _frontSignedUrl;
  String? _backSignedUrl;
  String? _pdfSignedUrl;

  @override
  void initState() {
    super.initState();
    _member = widget.args.member;
    _loadKyc();
  }

  Future<void> _loadKyc() async {
    setState(() => _loadingKyc = true);
    try {
      final kyc = await _kycRepo.getUserKyc(_member.profile.id);
      String? frontUrl;
      String? backUrl;
      String? pdfUrl;
      if (kyc != null) {
        if (kyc.frontStoragePath != null) {
          frontUrl = await _kycRepo.createSignedDocumentUrl(
            kyc.frontStoragePath!,
          );
        }
        if (kyc.backStoragePath != null) {
          backUrl = await _kycRepo.createSignedDocumentUrl(
            kyc.backStoragePath!,
          );
        }
        if (kyc.pdfStoragePath != null) {
          pdfUrl = await _kycRepo.createSignedDocumentUrl(
            kyc.pdfStoragePath!,
          );
        }
      }
      if (mounted) {
        setState(() {
          _kyc = kyc;
          _frontSignedUrl = frontUrl;
          _backSignedUrl = backUrl;
          _pdfSignedUrl = pdfUrl;
        });
      }
    } catch (_) {
      // Keep null KYC if fetch fails
    } finally {
      if (mounted) setState(() => _loadingKyc = false);
    }
  }

  Future<void> _reviewKyc(KycStatus decision) async {
    String? reason;
    if (decision == KycStatus.rejected) {
      final ctrl = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject KYC'),
          content: TextField(
            controller: ctrl,
            maxLines: 3,
            inputFormatters: [TextInputRules.addressOrNotesFormatter],
            decoration: const InputDecoration(
              labelText: 'Rejection Reason',
              hintText: 'e.g. Blurry Aadhaar photo, please re-upload',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (reason == null || !mounted) return;
    }

    setState(() => _reviewingKyc = true);
    try {
      await _kycRepo.reviewUserKyc(
        userId: _member.profile.id,
        status: decision,
        rejectionReason: reason,
      );
      _changed = true;
      await _loadKyc();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              decision == KycStatus.verified
                  ? 'KYC marked as Verified'
                  : 'KYC rejected — user notified to re-upload',
            ),
          ),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _reviewingKyc = false);
    }
  }

  Future<void> _editUser() async {
    final res = await _navigator.openUserEditor(
      context,
      profile: _member.profile,
    );
    if (res?.updated == true && mounted) {
      _changed = true;
      try {
        final refreshed = await _authRepo.getProfile(_member.profile.id);
        if (refreshed != null && mounted) {
          setState(() {
            _member = NetworkMemberItem(
              profile: refreshed,
              business: _member.business,
              connection: _member.connection,
            );
          });
        }
      } catch (_) {
        // Keep changed flag so list still refreshes on pop
      }
    }
  }

  Future<void> _updateConnectionStatus(AccessStatus newStatus) async {
    final conn = _member.connection;
    final myUserId = context.read<AuthBloc>().state.profile?.id;
    if (conn == null || myUserId == null) return;

    setState(() => _updatingStatus = true);
    try {
      await _businessRepo.updateDistributorConnectionStatus(
        connectionId: conn.id,
        status: newStatus,
        approvedByUserId: myUserId,
      );
      if (mounted) {
        setState(() {
          _changed = true;
          _member = NetworkMemberItem(
            profile: _member.profile,
            business: _member.business,
            connection: ManufacturerDistributorConnection(
              id: conn.id,
              manufacturerBusinessId: conn.manufacturerBusinessId,
              distributorBusinessId: conn.distributorBusinessId,
              status: newStatus,
              distributorBusiness: conn.distributorBusiness,
              manufacturerBusiness: conn.manufacturerBusiness,
              createdAt: conn.createdAt,
            ),
          );
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Distributor status updated to ${newStatus.label}'),
          ),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = _member.profile;
    final business = _member.business;
    final conn = _member.connection;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        context.pop(NetworkMemberDetailResult(changed: _changed));
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('${user.userType.label} Details'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () =>
                context.pop(NetworkMemberDetailResult(changed: _changed)),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    UserAvatar(
                      name: user.fullName,
                      photoUrl: user.photoUrl,
                      radius: 32,
                      backgroundColor: _member.isDistributor
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.secondaryContainer,
                      foregroundColor: _member.isDistributor
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.colorScheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.fullName,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (user.nickName != null &&
                              user.nickName!.trim().isNotEmpty)
                            Text(
                              'Also known as ${user.nickName}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              StatusBadge(
                                label: user.userType.label,
                                color: _member.isDistributor
                                    ? Colors.teal
                                    : Colors.indigo,
                              ),
                              if (conn != null) StatusBadge.access(conn.status),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Text(
                        'Personal & Contact Details',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.phone_outlined),
                      title: const Text('Mobile Number'),
                      subtitle: Text(user.mobile.isNotEmpty ? user.mobile : '-'),
                      trailing: user.mobile.isNotEmpty
                          ? IconButton.filledTonal(
                              tooltip: 'Call ${user.fullName}',
                              icon: const Icon(Icons.call),
                              onPressed: () =>
                                  launchPhoneCall(context, user.mobile),
                            )
                          : null,
                    ),
                    if (user.email != null && user.email!.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.email_outlined),
                        title: const Text('Email'),
                        subtitle: Text(user.email!),
                      ),
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: const Text('Gender'),
                      subtitle: Text(user.gender.label),
                    ),
                    ListTile(
                      leading: const Icon(Icons.location_on_outlined),
                      title: const Text('Address'),
                      subtitle: Text(user.formattedAddress ?? 'Not provided'),
                    ),
                  ],
                ),
              ),
            ),
            if (business != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          'Business Details',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.storefront_outlined),
                        title: const Text('Business Name'),
                        subtitle: Text(business.businessName),
                      ),
                      ListTile(
                        leading: const Icon(Icons.qr_code_2),
                        title: const Text('Business Code'),
                        subtitle: Text(business.uniqueCode),
                      ),
                      ListTile(
                        leading: const Icon(Icons.pin_drop_outlined),
                        title: const Text('Business Address'),
                        subtitle:
                            Text(business.formattedAddress ?? 'Not provided'),
                      ),
                      if (conn != null) ...[
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              if (conn.status != AccessStatus.blocked)
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _updatingStatus
                                        ? null
                                        : () => _updateConnectionStatus(
                                              AccessStatus.blocked,
                                            ),
                                    icon: Icon(
                                      conn.status == AccessStatus.pending
                                          ? Icons.close_rounded
                                          : Icons.block,
                                    ),
                                    label: Text(
                                      conn.status == AccessStatus.pending
                                          ? 'Reject'
                                          : 'Block',
                                    ),
                                  ),
                                ),
                              if (conn.status != AccessStatus.blocked &&
                                  conn.status != AccessStatus.active)
                                const SizedBox(width: 10),
                              if (conn.status != AccessStatus.active)
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: _updatingStatus
                                        ? null
                                        : () => _updateConnectionStatus(
                                              AccessStatus.active,
                                            ),
                                    icon: Icon(
                                      conn.status == AccessStatus.blocked
                                          ? Icons.lock_open_outlined
                                          : Icons.check_circle_outline,
                                    ),
                                    label: Text(
                                      switch (conn.status) {
                                        AccessStatus.pending => 'Approve',
                                        AccessStatus.blocked => 'Unblock',
                                        AccessStatus.inactive => 'Activate',
                                        AccessStatus.active => 'Active',
                                      },
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            _buildKycCard(theme),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _editUser,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit Details'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKycCard(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    return Card(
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
                      color: colorScheme.primary,
                    ),
                  ),
                ),
                StatusBadge.kyc(_kyc?.status),
              ],
            ),
            const SizedBox(height: 10),
            if (_loadingKyc)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_kyc == null)
              Text(
                'This member has not submitted Aadhaar KYC yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Aadhaar: ${_showFullAadhaar ? _kyc!.formattedAadhaar : _kyc!.maskedAadhaar}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip: _showFullAadhaar ? 'Mask number' : 'Show full number',
                    icon: Icon(
                      _showFullAadhaar
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                    ),
                    onPressed: () =>
                        setState(() => _showFullAadhaar = !_showFullAadhaar),
                  ),
                ],
              ),
              Text(
                'Type: ${_kyc!.documentType.label}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              if (_kyc!.documentType == KycDocumentType.aadhaarImage) ...[
                Row(
                  children: [
                    if (_frontSignedUrl != null)
                      Expanded(
                        child: _KycDocPreviewTile(
                          label: 'Front',
                          url: _frontSignedUrl!,
                        ),
                      ),
                    if (_frontSignedUrl != null && _backSignedUrl != null)
                      const SizedBox(width: 10),
                    if (_backSignedUrl != null)
                      Expanded(
                        child: _KycDocPreviewTile(
                          label: 'Back',
                          url: _backSignedUrl!,
                        ),
                      ),
                  ],
                ),
              ] else if (_pdfSignedUrl != null) ...[
                OutlinedButton.icon(
                  onPressed: () => launchExternalUrl(context, _pdfSignedUrl!),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('Open Aadhaar PDF'),
                ),
              ],
              if (_kyc!.status == KycStatus.rejected &&
                  _kyc!.rejectionReason != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Rejection Reason: ${_kyc!.rejectionReason}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  if (_kyc!.status != KycStatus.rejected)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _reviewingKyc
                            ? null
                            : () => _reviewKyc(KycStatus.rejected),
                        icon: const Icon(Icons.cancel_outlined),
                        label: const Text('Reject'),
                      ),
                    ),
                  if (_kyc!.status != KycStatus.rejected &&
                      _kyc!.status != KycStatus.verified)
                    const SizedBox(width: 10),
                  if (_kyc!.status != KycStatus.verified)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _reviewingKyc
                            ? null
                            : () => _reviewKyc(KycStatus.verified),
                        icon: const Icon(Icons.verified_outlined),
                        label: const Text('Verify KYC'),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KycDocPreviewTile extends StatelessWidget {
  const _KycDocPreviewTile({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall,
        ),
        const SizedBox(height: 4),
        InkWell(
          onTap: () => launchExternalUrl(context, url),
          borderRadius: BorderRadius.circular(8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  alignment: Alignment.center,
                  child: const Icon(Icons.broken_image_outlined),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
