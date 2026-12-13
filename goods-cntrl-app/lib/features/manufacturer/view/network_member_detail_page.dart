import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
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
  final _navigator = getIt<ManufacturerNavigator>();

  late NetworkMemberItem _member;
  bool _changed = false;
  bool _updatingStatus = false;

  @override
  void initState() {
    super.initState();
    _member = widget.args.member;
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
                                    icon: const Icon(Icons.block),
                                    label: const Text('Block'),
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
                                    icon: const Icon(Icons.check_circle_outline),
                                    label: const Text('Approve'),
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
}
