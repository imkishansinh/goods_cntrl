import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/widgets/status_badge.dart';
import '../../../domain/enums/app_enums.dart';
import '../../auth/bloc/auth_bloc.dart';

class PendingApprovalPage extends StatelessWidget {
  const PendingApprovalPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AuthBloc>().state;
    final theme = Theme.of(context);
    final isBlocked = state.status == AppAuthStatus.blocked;
    final isProfileBlocked = state.profile?.userStatus == UserStatus.blocked;
    final hasBlockedConnection =
        state.distributorConnections.any((c) => c.status == AccessStatus.blocked) ||
        state.dealerConnections.any((c) => c.status == AccessStatus.blocked);
    final hasInactiveConnection =
        state.distributorConnections.any((c) => c.status == AccessStatus.inactive) ||
        state.dealerConnections.any((c) => c.status == AccessStatus.inactive);

    final heading = !isBlocked
        ? 'Approval Pending'
        : isProfileBlocked
            ? 'Account Blocked'
            : hasBlockedConnection
                ? 'Connection Blocked'
                : hasInactiveConnection
                    ? 'Connection Inactive'
                    : 'Account Blocked';

    final badgeStatus = !isBlocked
        ? AccessStatus.pending
        : (!isProfileBlocked && !hasBlockedConnection && hasInactiveConnection)
            ? AccessStatus.inactive
            : AccessStatus.blocked;

    return Scaffold(
      appBar: AppBar(
        title: const Text('GoodsCntrl'),
        actions: [
          IconButton(
            tooltip: 'Sign Out',
            icon: const Icon(Icons.logout),
            onPressed: () =>
                context.read<AuthBloc>().add(const AppAuthSignOutRequested()),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isBlocked ? Icons.block_rounded : Icons.hourglass_top_rounded,
                  size: 64,
                  color: isBlocked ? theme.colorScheme.error : Colors.orange,
                ),
                const SizedBox(height: 16),
                Text(
                  heading,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  state.pendingReason ??
                      'Your account is currently awaiting approval.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (state.primaryBusiness != null) ...[
                  const SizedBox(height: 16),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.storefront_outlined),
                      title: Text(
                        state.primaryBusiness!.displayNameWithShortCode,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${state.profile?.userType.label ?? 'Business'} • Code: ${state.primaryBusiness!.uniqueCode}',
                      ),
                      trailing: StatusBadge.access(badgeStatus),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () =>
                      context.read<AuthBloc>().add(const AppAuthCheckRequested()),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh Status'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () =>
                      context.read<AuthBloc>().add(const AppAuthSignOutRequested()),
                  child: const Text('Sign Out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
