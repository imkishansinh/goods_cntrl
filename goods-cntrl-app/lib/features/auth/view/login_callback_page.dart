import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../bloc/auth_bloc.dart';

/// Handles `/login-callback` deep links from Supabase Auth (email verification,
/// magic links, etc.).
///
/// Displays a loading indicator while `supabase_flutter` exchanges the callback
/// token for a session, and surfaces actionable recovery UI when the link is
/// expired/already used (e.g. pre-fetched by Gmail), invalid, or times out.
class LoginCallbackPage extends StatefulWidget {
  const LoginCallbackPage({
    super.key,
    required this.callbackUri,
    this.timeout = const Duration(seconds: 10),
  });

  final Uri callbackUri;
  final Duration timeout;

  @override
  State<LoginCallbackPage> createState() => _LoginCallbackPageState();
}

class _LoginCallbackPageState extends State<LoginCallbackPage> {
  Timer? _timeoutTimer;
  String? _title;
  String? _message;

  @override
  void initState() {
    super.initState();
    _inspectInitialState();
  }

  @override
  void didUpdateWidget(covariant LoginCallbackPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.callbackUri != widget.callbackUri) {
      _timeoutTimer?.cancel();
      _title = null;
      _message = null;
      _inspectInitialState();
    }
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    super.dispose();
  }

  void _inspectInitialState() {
    final uriError = _extractErrorFromUri(widget.callbackUri);
    if (uriError != null) {
      _setFriendlyError(uriError.code, uriError.description);
      return;
    }

    final blocError = context.read<AuthBloc>().state.errorMessage;
    if (blocError != null && blocError.isNotEmpty) {
      _setFriendlyError(null, blocError);
      return;
    }

    _timeoutTimer = Timer(widget.timeout, () {
      if (!mounted) return;
      setState(() {
        _title = 'Could Not Complete Verification';
        _message =
            'We could not sign you in automatically from this link. '
            'Your email may already be verified — please sign in with your '
            'email and password.';
      });
    });
  }

  ({String? code, String description})? _extractErrorFromUri(Uri uri) {
    Map<String, String> fragmentParams = const {};
    if (uri.fragment.isNotEmpty && uri.fragment.contains('=')) {
      try {
        fragmentParams = Uri.splitQueryString(uri.fragment);
      } catch (_) {
        fragmentParams = const {};
      }
    }

    String? readParam(String key) =>
        uri.queryParameters[key] ?? fragmentParams[key];

    final errorCode = readParam('error_code');
    final errorDesc = readParam('error_description');
    final error = readParam('error');

    if (errorCode == null && errorDesc == null && error == null) {
      return null;
    }

    final rawMessage = (errorDesc ?? error ?? errorCode ?? '')
        .replaceAll('+', ' ')
        .trim();
    return (
      code: errorCode,
      description: rawMessage.isEmpty
          ? 'This verification link is invalid or has expired.'
          : rawMessage,
    );
  }

  void _setFriendlyError(String? errorCode, String rawMessage) {
    _timeoutTimer?.cancel();
    final lower = rawMessage.toLowerCase();

    if (errorCode == 'otp_expired' ||
        lower.contains('expired') ||
        lower.contains('invalid') ||
        lower.contains('otp')) {
      _title = 'Verification Link Expired or Already Used';
      _message =
          'This email link is no longer valid (some email apps preview links '
          'automatically). Your email may already be verified — try signing in '
          'with your email and password.';
    } else if (lower.contains('code verifier') || lower.contains('pkce')) {
      _title = 'Please Sign In to Continue';
      _message =
          'Your email has been verified, but this link was opened in a '
          'different session. Sign in with your email and password to continue.';
    } else {
      _title = 'Verification Failed';
      _message = rawMessage;
    }
  }

  void _goToSignIn() {
    context.read<AuthBloc>().add(const AppAuthErrorCleared());
    context.go('/sign-in');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BlocListener<AuthBloc, AppAuthState>(
      listenWhen: (prev, curr) =>
          curr.errorMessage != null &&
          curr.errorMessage!.isNotEmpty &&
          prev.errorMessage != curr.errorMessage,
      listener: (_, state) {
        setState(() {
          _setFriendlyError(null, state.errorMessage!);
        });
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: _message == null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 20),
                          Text(
                            'Verifying your email…',
                            style: theme.textTheme.titleMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Please wait a moment while we complete sign-in.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Icon(
                            Icons.mark_email_read_outlined,
                            size: 56,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _title ?? 'Verification Issue',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _message!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: _goToSignIn,
                            child: const Text('Go to Sign In'),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
