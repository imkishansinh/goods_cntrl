import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/text_input_rules.dart';
import '../../../data/repositories/auth_repository.dart';
import '../bloc/auth_bloc.dart';
import '../navigation/auth_navigator.dart';

class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key, this.initialInviteCode});

  final String? initialInviteCode;

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _inviteCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  final _authRepo = getIt<AuthRepository>();
  final _navigator = getIt<AuthNavigator>();

  @override
  void initState() {
    super.initState();
    final initial = widget.initialInviteCode ??
        context.read<AuthBloc>().state.pendingInviteCode;
    if (initial != null && initial.isNotEmpty) {
      _inviteCtrl.text = initial;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _inviteCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanQr() async {
    final code = await _navigator.openQrScanner(context);
    if (code != null && code.isNotEmpty && mounted) {
      setState(() => _inviteCtrl.text = code);
      context.read<AuthBloc>().add(AppAuthInviteCodeCaptured(code));
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final invite = _inviteCtrl.text.trim();
      if (invite.isNotEmpty) {
        context.read<AuthBloc>().add(AppAuthInviteCodeCaptured(invite));
      }

      final res = await _authRepo.signUpWithEmail(
        email: _emailCtrl.text,
        password: _passwordCtrl.text,
      );

      if (!mounted) return;
      if (res.session == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account created! Please verify your email and sign in.'),
          ),
        );
        _navigator.openSignIn(context);
      } else {
        context.read<AuthBloc>().add(const AppAuthCheckRequested());
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocListener<AuthBloc, AppAuthState>(
      listenWhen: (prev, curr) =>
          prev.pendingInviteCode != curr.pendingInviteCode &&
          curr.pendingInviteCode != null &&
          curr.pendingInviteCode!.isNotEmpty,
      listener: (context, state) {
        if (_inviteCtrl.text.trim() != state.pendingInviteCode) {
          _inviteCtrl.text = state.pendingInviteCode!;
        }
      },
      child: Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Join GoodsCntrl',
                  style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Have an invite code from a Manufacturer or Distributor? Enter or scan it below. Manufacturers can leave it blank.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _inviteCtrl,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [TextInputRules.codeFormatter],
                  decoration: InputDecoration(
                    labelText: 'Invite Code (Optional for Manufacturers)',
                    hintText: 'e.g. GC-8F3K2A',
                    prefixIcon: const Icon(Icons.confirmation_number_outlined),
                    suffixIcon: IconButton(
                      tooltip: 'Scan QR Code',
                      icon: const Icon(Icons.qr_code_scanner),
                      onPressed: _scanQr,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: (v) {
                    if (v == null || !v.contains('@')) return 'Enter a valid email';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscure,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.length < 6) return 'Minimum 6 characters';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _confirmCtrl,
                  obscureText: _obscure,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Confirm Password',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                  validator: (v) {
                    if (v != _passwordCtrl.text) return 'Passwords do not match';
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _loading ? null : _submit,
                  child: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Continue to Onboarding'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}
