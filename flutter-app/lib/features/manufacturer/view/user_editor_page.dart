import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../data/repositories/business_repository.dart';
import '../launcher/user_editor_launcher.dart';

class UserEditorPage extends StatefulWidget {
  const UserEditorPage({super.key, required this.args});

  final UserEditorArgs args;

  @override
  State<UserEditorPage> createState() => _UserEditorPageState();
}

class _UserEditorPageState extends State<UserEditorPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstCtrl;
  late final TextEditingController _lastCtrl;
  late final TextEditingController _nickCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _addressCtrl;
  bool _saving = false;

  final _businessRepo = getIt<BusinessRepository>();

  @override
  void initState() {
    super.initState();
    final p = widget.args.profile;
    _firstCtrl = TextEditingController(text: p.firstName);
    _lastCtrl = TextEditingController(text: p.lastName);
    _nickCtrl = TextEditingController(text: p.nickName ?? '');
    _mobileCtrl = TextEditingController(text: p.mobile);
    _addressCtrl = TextEditingController(text: p.address ?? '');
  }

  @override
  void dispose() {
    _firstCtrl.dispose();
    _lastCtrl.dispose();
    _nickCtrl.dispose();
    _mobileCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await _businessRepo.updateUserProfile(
        userId: widget.args.profile.id,
        firstName: _firstCtrl.text,
        lastName: _lastCtrl.text,
        nickName: _nickCtrl.text,
        mobile: _mobileCtrl.text,
        address: _addressCtrl.text,
      );
      if (mounted) {
        context.pop(const UserEditorResult(updated: true));
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Edit ${widget.args.profile.userType.label}')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _firstCtrl,
              decoration: const InputDecoration(labelText: 'First Name *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _lastCtrl,
              decoration: const InputDecoration(labelText: 'Last Name *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nickCtrl,
              decoration: const InputDecoration(labelText: 'Nick Name'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _mobileCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Mobile *'),
              validator: (v) =>
                  (v == null || v.trim().length < 8) ? 'Enter a valid mobile number' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _addressCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Address'),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save Details'),
            ),
          ],
        ),
      ),
    );
  }
}
