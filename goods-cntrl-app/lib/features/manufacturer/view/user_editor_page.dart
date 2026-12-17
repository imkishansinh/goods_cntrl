import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/utils/text_input_rules.dart';
import '../../../core/widgets/user_avatar.dart';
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
  late final TextEditingController _pincodeCtrl;
  String? _existingPhotoUrl;
  Uint8List? _newPhotoBytes;
  String? _newPhotoExt;
  bool _photoRemoved = false;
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
    _pincodeCtrl = TextEditingController(text: p.pincode ?? '');
    _existingPhotoUrl = p.photoUrl;
  }

  @override
  void dispose() {
    _firstCtrl.dispose();
    _lastCtrl.dispose();
    _nickCtrl.dispose();
    _mobileCtrl.dispose();
    _addressCtrl.dispose();
    _pincodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      String? updatedPhotoUrl = _existingPhotoUrl;
      var updatePhoto = false;

      if (_newPhotoBytes != null && _newPhotoExt != null) {
        updatedPhotoUrl = await _businessRepo.uploadMemberProfilePhoto(
          userId: widget.args.profile.id,
          bytes: _newPhotoBytes!,
          fileExtension: _newPhotoExt!,
        );
        updatePhoto = true;
      } else if (_photoRemoved) {
        updatedPhotoUrl = null;
        updatePhoto = true;
      }

      await _businessRepo.updateUserProfile(
        userId: widget.args.profile.id,
        firstName: _firstCtrl.text,
        lastName: _lastCtrl.text,
        nickName: _nickCtrl.text,
        mobile: _mobileCtrl.text,
        address: _addressCtrl.text,
        pincode: _pincodeCtrl.text,
        photoUrl: updatedPhotoUrl,
        updatePhoto: updatePhoto,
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
            Center(
              child: Column(
                children: [
                  ProfilePhotoPicker(
                    name: '${_firstCtrl.text} ${_lastCtrl.text}'.trim(),
                    photoUrl: _photoRemoved ? null : _existingPhotoUrl,
                    localImageBytes: _newPhotoBytes,
                    radius: 42,
                    isUploading: _saving,
                    onPhotoPicked: (bytes, ext) async {
                      setState(() {
                        _newPhotoBytes = bytes;
                        _newPhotoExt = ext;
                        _photoRemoved = false;
                      });
                    },
                    onPhotoRemoved: () async {
                      setState(() {
                        _newPhotoBytes = null;
                        _newPhotoExt = null;
                        _photoRemoved = true;
                      });
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Profile Photo (Optional)',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _firstCtrl,
              inputFormatters: [TextInputRules.personNameFormatter],
              decoration: const InputDecoration(labelText: 'First Name *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _lastCtrl,
              inputFormatters: [TextInputRules.personNameFormatter],
              decoration: const InputDecoration(labelText: 'Last Name *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nickCtrl,
              inputFormatters: [TextInputRules.personNameFormatter],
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
              inputFormatters: [TextInputRules.addressOrNotesFormatter],
              decoration: const InputDecoration(
                labelText: 'Address *',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Address is required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _pincodeCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                labelText: 'Pincode *',
                hintText: '6-digit pincode',
                prefixIcon: Icon(Icons.pin_drop_outlined),
              ),
              validator: (v) => validatePincode(v, required: true),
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
