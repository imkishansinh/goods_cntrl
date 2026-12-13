import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class OnboardingArgs extends Equatable {
  const OnboardingArgs({this.initialInviteCode});

  final String? initialInviteCode;

  @override
  List<Object?> get props => [initialInviteCode];
}

class OnboardingResult extends Equatable {
  const OnboardingResult({required this.completed});

  final bool completed;

  @override
  List<Object?> get props => [completed];
}

class OnboardingLauncher {
  static const routePath = '/onboarding';

  Future<OnboardingResult?> launch(
    BuildContext context, [
    OnboardingArgs args = const OnboardingArgs(),
  ]) {
    return context.push<OnboardingResult>(routePath, extra: args);
  }
}
