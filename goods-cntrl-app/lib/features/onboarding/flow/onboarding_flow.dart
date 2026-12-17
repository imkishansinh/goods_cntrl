import 'package:equatable/equatable.dart';
import 'package:flow_builder/flow_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/utils/text_input_rules.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../kyc/view/widgets/aadhaar_upload_form.dart';
import '../launcher/onboarding_launcher.dart';
import '../navigation/onboarding_navigator.dart';

enum _OnboardingRoleChoice { manufacturer, distributor, carpenter }

class _OnboardingFlowState extends Equatable {
  const _OnboardingFlowState({
    this.role,
    this.inviteCode,
    this.validatedInvite,
    this.firstName,
    this.lastName,
    this.nickName,
    this.gender = GenderType.male,
    this.mobile,
    this.address,
    this.pincode,
    this.photoBytes,
    this.photoExt,
    this.businessName,
    this.businessAddress,
    this.businessPincode,
    this.accountCreated = false,
  });

  final _OnboardingRoleChoice? role;
  final String? inviteCode;
  final InviteValidationResult? validatedInvite;
  final String? firstName;
  final String? lastName;
  final String? nickName;
  final GenderType gender;
  final String? mobile;
  final String? address;
  final String? pincode;
  final Uint8List? photoBytes;
  final String? photoExt;
  final String? businessName;
  final String? businessAddress;
  final String? businessPincode;
  final bool accountCreated;

  bool get shouldShowKycStep =>
      (role == _OnboardingRoleChoice.distributor ||
          role == _OnboardingRoleChoice.carpenter) &&
      (validatedInvite?.effectiveKycPolicy ?? KycPolicy.optional) !=
          KycPolicy.disabled;

  bool get hasPersonalDetails =>
      firstName != null &&
      lastName != null &&
      mobile != null &&
      address != null &&
      pincode != null;

  _OnboardingFlowState copyWith({
    _OnboardingRoleChoice? role,
    String? inviteCode,
    InviteValidationResult? validatedInvite,
    String? firstName,
    String? lastName,
    String? nickName,
    GenderType? gender,
    String? mobile,
    String? address,
    String? pincode,
    Uint8List? photoBytes,
    String? photoExt,
    bool clearPhoto = false,
    String? businessName,
    String? businessAddress,
    String? businessPincode,
    bool? accountCreated,
  }) {
    return _OnboardingFlowState(
      role: role ?? this.role,
      inviteCode: inviteCode ?? this.inviteCode,
      validatedInvite: validatedInvite ?? this.validatedInvite,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      nickName: nickName ?? this.nickName,
      gender: gender ?? this.gender,
      mobile: mobile ?? this.mobile,
      address: address ?? this.address,
      pincode: pincode ?? this.pincode,
      photoBytes: clearPhoto ? null : (photoBytes ?? this.photoBytes),
      photoExt: clearPhoto ? null : (photoExt ?? this.photoExt),
      businessName: businessName ?? this.businessName,
      businessAddress: businessAddress ?? this.businessAddress,
      businessPincode: businessPincode ?? this.businessPincode,
      accountCreated: accountCreated ?? this.accountCreated,
    );
  }

  @override
  List<Object?> get props => [
        role,
        inviteCode,
        validatedInvite,
        firstName,
        lastName,
        nickName,
        gender,
        mobile,
        address,
        pincode,
        photoBytes,
        photoExt,
        businessName,
        businessAddress,
        businessPincode,
        accountCreated,
      ];
}

class OnboardingFlowPage extends StatelessWidget {
  const OnboardingFlowPage({super.key, this.args = const OnboardingArgs()});

  final OnboardingArgs args;

  @override
  Widget build(BuildContext context) {
    final fallbackInvite =
        args.initialInviteCode ?? context.read<AuthBloc>().state.pendingInviteCode;

    return FlowBuilder<_OnboardingFlowState>(
      state: _OnboardingFlowState(inviteCode: fallbackInvite),
      onComplete: (_) {
        context.read<AuthBloc>()
          ..add(const AppAuthInviteCodeCleared())
          ..add(const AppAuthCheckRequested());
        if (context.canPop()) {
          context.pop(const OnboardingResult(completed: true));
        }
      },
      onGeneratePages: (state, pages) {
        return [
          MaterialPage(
            child: _RoleAndInviteStep(initialInviteCode: state.inviteCode),
          ),
          if (state.role != null)
            MaterialPage(
              child: _PersonalDetailsStep(flowState: state),
            ),
          if (state.hasPersonalDetails &&
              (state.role == _OnboardingRoleChoice.manufacturer ||
                  state.role == _OnboardingRoleChoice.distributor))
            MaterialPage(
              child: _BusinessDetailsStep(flowState: state),
            ),
          if (state.accountCreated && state.shouldShowKycStep)
            MaterialPage(
              child: _KycOnboardingStep(flowState: state),
            ),
        ];
      },
    );
  }
}

class _RoleAndInviteStep extends StatefulWidget {
  const _RoleAndInviteStep({this.initialInviteCode});

  final String? initialInviteCode;

  @override
  State<_RoleAndInviteStep> createState() => _RoleAndInviteStepState();
}

class _RoleAndInviteStepState extends State<_RoleAndInviteStep> {
  final _codeCtrl = TextEditingController();
  bool _checking = false;
  final _businessRepo = getIt<BusinessRepository>();
  final _navigator = getIt<OnboardingNavigator>();

  @override
  void initState() {
    super.initState();
    if (widget.initialInviteCode != null) {
      _codeCtrl.text = widget.initialInviteCode!;
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanQr() async {
    final code = await _navigator.openQrScanner(context);
    if (code != null && code.isNotEmpty && mounted) {
      setState(() => _codeCtrl.text = code);
    }
  }

  Future<void> _validateInviteAndContinue() async {
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter or scan an invite code.')),
      );
      return;
    }

    setState(() => _checking = true);
    try {
      final result = await _businessRepo.validateInviteCode(code);
      if (!mounted) return;
      if (result == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invite code not found or business is not active yet.'),
          ),
        );
        return;
      }

      final role = result.businessType == BusinessType.manufacturer
          ? _OnboardingRoleChoice.distributor
          : _OnboardingRoleChoice.carpenter;

      context.flow<_OnboardingFlowState>().update(
            (s) => s.copyWith(
              role: role,
              inviteCode: code.toUpperCase(),
              validatedInvite: result,
            ),
          );
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _continueAsManufacturer() {
    context.flow<_OnboardingFlowState>().update(
          (s) => s.copyWith(role: _OnboardingRoleChoice.manufacturer),
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Setup Your Account'),
        actions: [
          IconButton(
            tooltip: 'Sign Out',
            icon: const Icon(Icons.logout),
            onPressed: () =>
                context.read<AuthBloc>().add(const AppAuthSignOutRequested()),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Step 1 of 3 — How are you joining GoodsCntrl?',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.qr_code_2, color: theme.colorScheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Join with an Invite Code (Distributor / Carpenter)',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Distributors join via a Manufacturer invite code. Carpenters join via a Distributor invite code.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [TextInputRules.codeFormatter],
                    decoration: InputDecoration(
                      labelText: 'Business Invite Code',
                      hintText: 'e.g. GC-8F3K2A',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.qr_code_scanner),
                        tooltip: 'Scan QR Code',
                        onPressed: _scanQr,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: _checking ? null : _validateInviteAndContinue,
                    child: _checking
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Verify Invite Code & Continue'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text('OR', style: theme.textTheme.labelMedium),
              ),
              const Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.factory_outlined, color: theme.colorScheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Register as a Manufacturer',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Create your Manufacturer business profile. GoodsCntrl Admin will review and activate your account.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton(
                    onPressed: _checking ? null : _continueAsManufacturer,
                    child: const Text('Continue as Manufacturer'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonalDetailsStep extends StatefulWidget {
  const _PersonalDetailsStep({required this.flowState});

  final _OnboardingFlowState flowState;

  @override
  State<_PersonalDetailsStep> createState() => _PersonalDetailsStepState();
}

class _PersonalDetailsStepState extends State<_PersonalDetailsStep> {
  final _formKey = GlobalKey<FormState>();
  final _firstCtrl = TextEditingController();
  final _lastCtrl = TextEditingController();
  final _nickCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _pincodeCtrl = TextEditingController();
  GenderType _gender = GenderType.male;
  Uint8List? _photoBytes;
  String? _photoExt;
  bool _submitting = false;

  final _authRepo = getIt<AuthRepository>();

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

  Future<void> _next() async {
    if (!_formKey.currentState!.validate()) return;

    // Carpenter completes onboarding directly after personal details
    if (widget.flowState.role == _OnboardingRoleChoice.carpenter) {
      setState(() => _submitting = true);
      try {
        String? photoUrl;
        if (_photoBytes != null && _photoExt != null) {
          photoUrl = await _authRepo.uploadProfilePhoto(
            bytes: _photoBytes!,
            fileExtension: _photoExt!,
          );
        }
        await _authRepo.completeCarpenterOnboarding(
          inviteCode: widget.flowState.inviteCode!,
          firstName: _firstCtrl.text,
          lastName: _lastCtrl.text,
          nickName: _nickCtrl.text,
          gender: _gender,
          mobile: _mobileCtrl.text,
          address: _addressCtrl.text,
          pincode: _pincodeCtrl.text,
          photoUrl: photoUrl,
        );
        if (mounted) {
          if (widget.flowState.shouldShowKycStep) {
            context.flow<_OnboardingFlowState>().update(
                  (s) => s.copyWith(
                    firstName: _firstCtrl.text,
                    lastName: _lastCtrl.text,
                    nickName: _nickCtrl.text,
                    gender: _gender,
                    mobile: _mobileCtrl.text,
                    address: _addressCtrl.text,
                    pincode: _pincodeCtrl.text,
                    photoBytes: _photoBytes,
                    photoExt: _photoExt,
                    accountCreated: true,
                  ),
                );
          } else {
            context.flow<_OnboardingFlowState>().complete(
                  (s) => s.copyWith(
                    firstName: _firstCtrl.text,
                    lastName: _lastCtrl.text,
                    nickName: _nickCtrl.text,
                    gender: _gender,
                    mobile: _mobileCtrl.text,
                    address: _addressCtrl.text,
                    pincode: _pincodeCtrl.text,
                    photoBytes: _photoBytes,
                    photoExt: _photoExt,
                  ),
                );
          }
        }
      } on AppFailure catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
        }
      } finally {
        if (mounted) setState(() => _submitting = false);
      }
      return;
    }

    context.flow<_OnboardingFlowState>().update(
          (s) => s.copyWith(
            firstName: _firstCtrl.text,
            lastName: _lastCtrl.text,
            nickName: _nickCtrl.text,
            gender: _gender,
            mobile: _mobileCtrl.text,
            address: _addressCtrl.text,
            pincode: _pincodeCtrl.text,
            photoBytes: _photoBytes,
            photoExt: _photoExt,
            clearPhoto: _photoBytes == null,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final isCarpenter = widget.flowState.role == _OnboardingRoleChoice.carpenter;
    final invite = widget.flowState.validatedInvite;

    return Scaffold(
      appBar: AppBar(title: const Text('Personal Details')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (invite != null) ...[
              Card(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.verified_outlined),
                  title: Text(
                    'Joining ${invite.businessName}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    isCarpenter
                        ? 'Role: Carpenter'
                        : 'Role: Distributor (Manufacturer approval required)',
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Center(
              child: Column(
                children: [
                  ProfilePhotoPicker(
                    name: '${_firstCtrl.text} ${_lastCtrl.text}'.trim(),
                    localImageBytes: _photoBytes,
                    radius: 42,
                    onPhotoPicked: (bytes, ext) async {
                      setState(() {
                        _photoBytes = bytes;
                        _photoExt = ext;
                      });
                    },
                    onPhotoRemoved: () async {
                      setState(() {
                        _photoBytes = null;
                        _photoExt = null;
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
              textCapitalization: TextCapitalization.words,
              inputFormatters: [TextInputRules.personNameFormatter],
              decoration: const InputDecoration(labelText: 'First Name *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _lastCtrl,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [TextInputRules.personNameFormatter],
              decoration: const InputDecoration(labelText: 'Last Name *'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nickCtrl,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [TextInputRules.personNameFormatter],
              decoration: const InputDecoration(labelText: 'Nick Name (Optional)'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<GenderType>(
              initialValue: _gender,
              decoration: const InputDecoration(labelText: 'Gender *'),
              items: GenderType.values
                  .map((g) => DropdownMenuItem(value: g, child: Text(g.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _gender = v);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _mobileCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Mobile Number *',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: (v) =>
                  (v == null || v.trim().length < 8) ? 'Enter a valid mobile number' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _addressCtrl,
              maxLines: 2,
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
              onPressed: _submitting ? null : _next,
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(isCarpenter ? 'Complete Setup' : 'Next: Business Details'),
            ),
          ],
        ),
      ),
    );
  }
}

class _BusinessDetailsStep extends StatefulWidget {
  const _BusinessDetailsStep({required this.flowState});

  final _OnboardingFlowState flowState;

  @override
  State<_BusinessDetailsStep> createState() => _BusinessDetailsStepState();
}

class _BusinessDetailsStepState extends State<_BusinessDetailsStep> {
  final _formKey = GlobalKey<FormState>();
  final _businessNameCtrl = TextEditingController();
  final _businessAddressCtrl = TextEditingController();
  final _businessPincodeCtrl = TextEditingController();
  bool _submitting = false;

  final _authRepo = getIt<AuthRepository>();

  @override
  void dispose() {
    _businessNameCtrl.dispose();
    _businessAddressCtrl.dispose();
    _businessPincodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      final s = widget.flowState;
      String? photoUrl;
      if (s.photoBytes != null && s.photoExt != null) {
        photoUrl = await _authRepo.uploadProfilePhoto(
          bytes: s.photoBytes!,
          fileExtension: s.photoExt!,
        );
      }

      if (s.role == _OnboardingRoleChoice.manufacturer) {
        await _authRepo.completeManufacturerOnboarding(
          firstName: s.firstName!,
          lastName: s.lastName!,
          nickName: s.nickName,
          gender: s.gender,
          mobile: s.mobile!,
          address: s.address!,
          pincode: s.pincode!,
          businessName: _businessNameCtrl.text,
          businessAddress: _businessAddressCtrl.text,
          businessPincode: _businessPincodeCtrl.text,
          photoUrl: photoUrl,
        );
      } else {
        await _authRepo.completeDistributorOnboarding(
          inviteCode: s.inviteCode!,
          firstName: s.firstName!,
          lastName: s.lastName!,
          nickName: s.nickName,
          gender: s.gender,
          mobile: s.mobile!,
          address: s.address!,
          pincode: s.pincode!,
          businessName: _businessNameCtrl.text,
          businessAddress: _businessAddressCtrl.text,
          businessPincode: _businessPincodeCtrl.text,
          photoUrl: photoUrl,
        );
      }

      if (mounted) {
        if (s.shouldShowKycStep) {
          context.flow<_OnboardingFlowState>().update(
                (cur) => cur.copyWith(
                  businessName: _businessNameCtrl.text,
                  businessAddress: _businessAddressCtrl.text,
                  businessPincode: _businessPincodeCtrl.text,
                  accountCreated: true,
                ),
              );
        } else {
          context.flow<_OnboardingFlowState>().complete(
                (cur) => cur.copyWith(
                  businessName: _businessNameCtrl.text,
                  businessAddress: _businessAddressCtrl.text,
                  businessPincode: _businessPincodeCtrl.text,
                ),
              );
        }
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isManufacturer = widget.flowState.role == _OnboardingRoleChoice.manufacturer;
    return Scaffold(
      appBar: AppBar(title: const Text('Business Details')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              isManufacturer
                  ? 'Tell us about your Manufacturer business'
                  : 'Tell us about your Distributor business',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _businessNameCtrl,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [TextInputRules.businessOrProductNameFormatter],
              decoration: const InputDecoration(
                labelText: 'Business Name *',
                prefixIcon: Icon(Icons.storefront_outlined),
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _businessAddressCtrl,
              maxLines: 3,
              inputFormatters: [TextInputRules.addressOrNotesFormatter],
              decoration: const InputDecoration(
                labelText: 'Business Address *',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Business address is required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _businessPincodeCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                labelText: 'Business Pincode *',
                hintText: '6-digit pincode',
                prefixIcon: Icon(Icons.pin_drop_outlined),
              ),
              validator: (v) => validatePincode(v, required: true),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Submit for Approval'),
            ),
          ],
        ),
      ),
    );
  }
}

class _KycOnboardingStep extends StatelessWidget {
  const _KycOnboardingStep({required this.flowState});

  final _OnboardingFlowState flowState;

  void _finish(BuildContext context) {
    context.flow<_OnboardingFlowState>().complete((cur) => cur);
  }

  @override
  Widget build(BuildContext context) {
    final policy =
        flowState.validatedInvite?.effectiveKycPolicy ?? KycPolicy.optional;
    final isMandatory = policy == KycPolicy.mandatory;
    final theme = Theme.of(context);

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Aadhaar KYC'),
          actions: [
            TextButton(
              onPressed: () => _finish(context),
              child: const Text('Skip'),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              isMandatory
                  ? 'Verify your identity (Required by Manufacturer)'
                  : 'Verify your identity (Optional)',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isMandatory
                  ? 'You can skip this step now and explore the app, but your Manufacturer must verify your Aadhaar KYC before you can place or manage orders.'
                  : 'Upload your Aadhaar card now or skip and complete it later from the Home screen or Profile.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            AadhaarUploadForm(
              submitLabel: 'Submit KYC & Continue',
              secondaryAction: OutlinedButton(
                onPressed: () => _finish(context),
                child: const Text('Skip for now'),
              ),
              onSubmitted: () => _finish(context),
            ),
          ],
        ),
      ),
    );
  }
}
