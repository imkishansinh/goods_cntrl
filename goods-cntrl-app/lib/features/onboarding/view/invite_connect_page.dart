import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../auth/bloc/auth_bloc.dart';

/// Handles `/invite/connect/:code` when an already-authenticated user opens
/// an invite deep link.
class InviteConnectPage extends StatefulWidget {
  const InviteConnectPage({
    super.key,
    required this.inviteCode,
    this.businessRepository,
  });

  final String inviteCode;
  final BusinessRepository? businessRepository;

  @override
  State<InviteConnectPage> createState() => _InviteConnectPageState();
}

class _InviteConnectPageState extends State<InviteConnectPage> {
  late final BusinessRepository _businessRepo;

  InviteValidationResult? _validated;
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  String _roleHomeFor(UserType? userType) => switch (userType) {
        UserType.manufacturer => '/manufacturer/orders',
        UserType.distributor => '/distributor/orders',
        UserType.dealer => '/dealer/orders',
        UserType.carpenter => '/carpenter/catalog',
        _ => '/manufacturer/orders',
      };

  @override
  void initState() {
    super.initState();
    _businessRepo = widget.businessRepository ?? getIt<BusinessRepository>();
    _validateInvite();
  }

  bool _isCompatible(UserType userType, BusinessType targetType) {
    return switch (userType) {
      UserType.distributor => targetType == BusinessType.manufacturer,
      UserType.dealer => targetType == BusinessType.distributor,
      UserType.carpenter =>
        targetType == BusinessType.distributor ||
            targetType == BusinessType.dealer,
      _ => false,
    };
  }

  String _expectedPartnerLabel(UserType userType) => switch (userType) {
        UserType.distributor => 'Manufacturer',
        UserType.dealer => 'Distributor',
        UserType.carpenter => 'Distributor or Dealer',
        _ => 'Partner',
      };

  Future<void> _validateInvite() async {
    final userType = context.read<AuthBloc>().state.profile?.userType;

    if (userType == null ||
        (userType != UserType.distributor &&
            userType != UserType.dealer &&
            userType != UserType.carpenter)) {
      setState(() {
        _loading = false;
        _error =
            'Only Distributors, Dealers, and Carpenters can connect to a business using an invite link.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _businessRepo.validateInviteCode(widget.inviteCode);
      if (!mounted) return;
      if (result == null) {
        setState(() {
          _error =
              'Invite code "${widget.inviteCode}" is invalid or no longer active.';
          _loading = false;
        });
        return;
      }

      if (!_isCompatible(userType, result.businessType)) {
        setState(() {
          _error =
              'This invite belongs to a ${result.businessType.label} (${result.businessName}). '
              'As a ${userType.label}, you can only connect using a ${_expectedPartnerLabel(userType)} invite code.';
          _loading = false;
        });
        return;
      }

      setState(() {
        _validated = result;
        _loading = false;
      });
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Unable to verify invite code. Please try again.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _confirmConnect() async {
    setState(() => _submitting = true);
    try {
      await _businessRepo.connectBusinessByCode(widget.inviteCode);
      if (!mounted) return;
      final userType = context.read<AuthBloc>().state.profile?.userType;
      context.read<AuthBloc>()
        ..add(const AppAuthInviteCodeCleared())
        ..add(const AppAuthCheckRequested());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Connection submitted for ${_validated?.businessName ?? widget.inviteCode}!',
          ),
        ),
      );
      context.go(_roleHomeFor(userType));
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _dismissAndGoHome() {
    final userType = context.read<AuthBloc>().state.profile?.userType;
    context.read<AuthBloc>().add(const AppAuthInviteCodeCleared());
    context.go(_roleHomeFor(userType));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Business Invite'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _submitting ? null : _dismissAndGoHome,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.link_off_rounded,
                                  size: 48,
                                  color: theme.colorScheme.error,
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'Cannot Use Invite Link',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                FilledButton(
                                  onPressed: _dismissAndGoHome,
                                  child: const Text('Go to Dashboard'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Icon(
                                  Icons.storefront_rounded,
                                  size: 48,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  'Connect to ${_validated!.businessName}?',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Invite Code: ${widget.inviteCode}',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Confirm to connect with this ${_validated!.businessType.label}.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                FilledButton.icon(
                                  onPressed:
                                      _submitting ? null : _confirmConnect,
                                  icon: _submitting
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.add_link),
                                  label: const Text('Connect'),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed:
                                      _submitting ? null : _dismissAndGoHome,
                                  child: const Text('Cancel'),
                                ),
                              ],
                            ),
                          ),
                        ),
            ),
          ),
        ),
      ),
    );
  }
}
