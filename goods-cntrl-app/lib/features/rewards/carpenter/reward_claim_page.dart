import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../app/router/deep_link_normalizer.dart';
import '../../../core/errors/failures.dart';
import '../../../core/widgets/qr_scanner_page.dart';
import '../../../data/repositories/reward_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/reward.dart';
import '../../auth/bloc/auth_bloc.dart';

class RewardClaimPage extends StatefulWidget {
  const RewardClaimPage({super.key, required this.token});

  final String token;

  @override
  State<RewardClaimPage> createState() => _RewardClaimPageState();
}

class _RewardClaimPageState extends State<RewardClaimPage> {
  final _rewardRepo = getIt<RewardRepository>();

  bool _loading = true;
  RewardScanResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _processClaim();
  }

  Future<void> _processClaim() async {
    final authState = context.read<AuthBloc>().state;
    if (authState.profile?.userType != UserType.carpenter) {
      setState(() {
        _loading = false;
        _error = 'Reward QR codes can only be claimed by Carpenter accounts.';
      });
      return;
    }

    final cleanToken = widget.token.trim().toUpperCase();
    if (cleanToken.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'Invalid or empty reward QR code.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });

    try {
      final res = await _rewardRepo.claimRewardQr(cleanToken);
      if (mounted) {
        setState(() {
          _loading = false;
          _result = res;
        });
      }
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _scanAnother() async {
    final raw = await context.push<String>(
      QrScannerLauncher.routePath,
      extra: const QrScannerArgs(
        title: 'Scan Reward QR',
        returnRaw: true,
      ),
    );
    if (raw == null || !mounted) return;
    final nextToken = DeepLinkNormalizer.extractRewardTokenFromRaw(raw);
    if (nextToken == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Not a valid GoodsCntrl reward QR code.')),
      );
      return;
    }
    context.pushReplacement('/reward/$nextToken');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCarpenter =
        context.watch<AuthBloc>().state.profile?.userType == UserType.carpenter;

    return Scaffold(
      appBar: AppBar(title: const Text('Reward Claim')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _loading
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(
                        'Validating QR & claiming points...',
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                : _result != null
                    ? _buildSuccessCard(theme, _result!)
                    : _buildErrorCard(theme, _error ?? 'Could not claim QR.', isCarpenter),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccessCard(ThemeData theme, RewardScanResult res) {
    final approved = res.isApproved;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 34,
              backgroundColor:
                  (approved ? Colors.green : Colors.orange).withValues(alpha: 0.14),
              child: Icon(
                approved ? Icons.stars_rounded : Icons.hourglass_top_rounded,
                size: 38,
                color: approved ? Colors.green : Colors.orange,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              approved
                  ? '+${res.points} Points Added!'
                  : '+${res.points} Points Requested',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              approved
                  ? 'Credited to your ${res.manufacturerName} balance.'
                  : 'Your scan request is pending ${res.manufacturerName} approval.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    res.productName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Lot ${res.lotCode} • Available Balance: ${res.availablePoints} pts',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _scanAnother,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Scan Another QR'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => context.go('/carpenter/rewards'),
                child: const Text('View Rewards Wallet'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(ThemeData theme, String message, bool isCarpenter) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: theme.colorScheme.errorContainer,
              child: Icon(
                Icons.error_outline_rounded,
                size: 34,
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Could Not Claim Reward',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            if (isCarpenter) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _scanAnother,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan Another QR'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => context.go('/'),
                child: const Text('Go to Home'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
