import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../app/di/injection.dart';
import '../../core/errors/failures.dart';
import '../../core/utils/external_launcher.dart';
import '../../core/utils/text_input_rules.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/business_repository.dart';
import '../../domain/enums/app_enums.dart';
import '../../domain/models/business.dart';
import '../../domain/models/user_profile.dart';
import '../../features/auth/bloc/auth_bloc.dart';
import '../../features/kyc/launcher/kyc_launcher.dart';
import '../../features/manufacturer/launcher/manufacturer_config_launcher.dart';
import '../../features/notifications/view/notification_bell_button.dart';
import 'business_qr_dialog.dart';
import 'location_capture_field.dart';
import 'qr_scanner_page.dart';
import 'status_badge.dart';
import 'user_avatar.dart';
import 'visiting_card_upload_field.dart';

class ProfileTabView extends StatefulWidget {
  const ProfileTabView({super.key});

  @override
  State<ProfileTabView> createState() => _ProfileTabViewState();
}

class _ProfileTabViewState extends State<ProfileTabView> {
  final _authRepo = getIt<AuthRepository>();
  final _businessRepo = getIt<BusinessRepository>();
  final _qrLauncher = getIt<QrScannerLauncher>();
  final _kycLauncher = getIt<KycLauncher>();
  final _mfgConfigLauncher = getIt<ManufacturerConfigLauncher>();

  bool _uploadingPhoto = false;
  String? _loadedCardBusinessId;
  String? _frontCardSignedUrl;
  String? _backCardSignedUrl;

  Future<void> _ensureVisitingCardUrlsLoaded(Business? business) async {
    if (business == null || business.id == _loadedCardBusinessId) return;
    _loadedCardBusinessId = business.id;
    String? frontUrl;
    String? backUrl;
    if (business.visitingCardFrontPath != null) {
      frontUrl = await _authRepo.createVisitingCardSignedUrl(
        business.visitingCardFrontPath!,
      );
    }
    if (business.visitingCardBackPath != null) {
      backUrl = await _authRepo.createVisitingCardSignedUrl(
        business.visitingCardBackPath!,
      );
    }
    if (mounted) {
      setState(() {
        _frontCardSignedUrl = frontUrl;
        _backCardSignedUrl = backUrl;
      });
    }
  }

  Future<void> _uploadPhoto(Uint8List bytes, String ext) async {
    setState(() => _uploadingPhoto = true);
    try {
      final url = await _authRepo.uploadProfilePhoto(
        bytes: bytes,
        fileExtension: ext,
      );
      await _authRepo.updateMyProfilePhoto(url);
      if (!mounted) return;
      context.read<AuthBloc>().add(const AppAuthCheckRequested());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo updated')),
      );
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _removePhoto() async {
    setState(() => _uploadingPhoto = true);
    try {
      await _authRepo.updateMyProfilePhoto(null);
      if (!mounted) return;
      context.read<AuthBloc>().add(const AppAuthCheckRequested());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo removed')),
      );
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _editPersonalDetails(UserProfile profile) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditMyPersonalDetailsSheet(
        profile: profile,
        businessRepo: _businessRepo,
      ),
    );
    if (saved == true && mounted) {
      context.read<AuthBloc>().add(const AppAuthCheckRequested());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Personal details updated')),
      );
    }
  }

  Future<void> _editBusinessDetails(Business business) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditMyBusinessDetailsSheet(
        business: business,
        existingFrontUrl: _frontCardSignedUrl,
        existingBackUrl: _backCardSignedUrl,
        authRepo: _authRepo,
        businessRepo: _businessRepo,
      ),
    );
    if (saved == true && mounted) {
      _loadedCardBusinessId = null;
      context.read<AuthBloc>().add(const AppAuthCheckRequested());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Business details updated')),
      );
    }
  }

  Future<void> _connectAnotherBusiness() async {
    final codeCtrl = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Connect Another Business'),
        content: TextField(
          controller: codeCtrl,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [TextInputRules.codeFormatter],
          decoration: InputDecoration(
            labelText: 'Business Invite Code',
            hintText: 'e.g. GC-8F3K2A',
            suffixIcon: IconButton(
              icon: const Icon(Icons.qr_code_scanner),
              onPressed: () async {
                final scanned = await _qrLauncher.launch(ctx);
                if (scanned != null && scanned.isNotEmpty) {
                  codeCtrl.text = scanned;
                }
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(codeCtrl.text.trim()),
            child: const Text('Connect'),
          ),
        ],
      ),
    );
    codeCtrl.dispose();

    if (submitted == null || submitted.isEmpty || !mounted) return;
    try {
      await _businessRepo.connectBusinessByCode(submitted);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Business connection submitted!')),
      );
      context.read<AuthBloc>().add(const AppAuthCheckRequested());
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final profile = authState.profile;
    final business = authState.primaryBusiness;
    final theme = Theme.of(context);
    final dateFmt = DateFormat('dd MMM yyyy');

    if (profile == null) {
      return const Center(child: CircularProgressIndicator());
    }

    _ensureVisitingCardUrlsLoaded(business);

    final canInviteDownstream = profile.userType == UserType.manufacturer ||
        profile.userType == UserType.distributor ||
        profile.userType == UserType.dealer;
    final canConnectUpstream = profile.userType == UserType.distributor ||
        profile.userType == UserType.dealer ||
        profile.userType == UserType.carpenter;
    final isBusinessOwner = authState.userBusinesses.any(
      (ub) =>
          ub.businessId == business?.id &&
          (ub.userRole == BusinessRole.mo ||
              ub.userRole == BusinessRole.doRole ||
              ub.userRole == BusinessRole.dlo),
    );

    final inviteTargetLabel = switch (profile.userType) {
      UserType.manufacturer => 'Distributor',
      UserType.distributor => 'Dealer / Carpenter',
      UserType.dealer => 'Carpenter',
      _ => 'Partner',
    };

    final connectUpstreamLabel = switch (profile.userType) {
      UserType.distributor => 'Connect Another Manufacturer',
      UserType.dealer => 'Connect Another Distributor',
      _ => 'Connect Another Distributor / Dealer',
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: const [NotificationBellButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ProfilePhotoPicker(
                        name: profile.fullName,
                        photoUrl: profile.photoUrl,
                        radius: 30,
                        isUploading: _uploadingPhoto,
                        onPhotoPicked: _uploadPhoto,
                        onPhotoRemoved: _removePhoto,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.displayName,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              profile.userType.label,
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (profile.mobile.isNotEmpty) Text(profile.mobile),
                            if (profile.email != null)
                              Text(
                                profile.email!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            if (profile.formattedAddress != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                profile.formattedAddress!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit Personal Details',
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () => _editPersonalDetails(profile),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cake_outlined,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Birth Date: ${profile.birthDate != null ? dateFmt.format(profile.birthDate!) : 'Not set'}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      if (profile.anniversaryDate != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.celebration_outlined,
                              size: 16,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Anniversary: ${dateFmt.format(profile.anniversaryDate!)}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (business != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.storefront_outlined),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                business.displayNameWithShortCode,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                'Invite Code: ${business.uniqueCode}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isBusinessOwner)
                          IconButton(
                            tooltip: 'Edit Business Details',
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            onPressed: () => _editBusinessDetails(business),
                          ),
                        if (canInviteDownstream)
                          IconButton(
                            tooltip: 'Show Invite QR',
                            icon: const Icon(Icons.qr_code_2),
                            onPressed: () {
                              showDialog<void>(
                                context: context,
                                builder: (_) => BusinessQrDialog(
                                  businessName: business.businessName,
                                  uniqueCode: business.uniqueCode,
                                  targetRoleLabel: inviteTargetLabel,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (business.gstNumber != null &&
                        business.gstNumber!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          'GSTIN: ${business.gstNumber}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    if (business.formattedAddress != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          'Address: ${business.formattedAddress}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    if (business.hasGpsLocation)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => launchExternalUrl(
                            context,
                            business.googleMapsUrl!,
                          ),
                          icon: const Icon(Icons.map_outlined, size: 16),
                          label: const Text('View GPS Location on Maps'),
                        ),
                      ),
                    if (_frontCardSignedUrl != null ||
                        _backCardSignedUrl != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (_frontCardSignedUrl != null)
                            Expanded(
                              child: _VisitingCardPreview(
                                label: 'Visiting Card (Front)',
                                url: _frontCardSignedUrl!,
                              ),
                            ),
                          if (_frontCardSignedUrl != null &&
                              _backCardSignedUrl != null)
                            const SizedBox(width: 8),
                          if (_backCardSignedUrl != null)
                            Expanded(
                              child: _VisitingCardPreview(
                                label: 'Visiting Card (Back)',
                                url: _backCardSignedUrl!,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (profile.userType == UserType.manufacturer && business != null) ...[
            const SizedBox(height: 12),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: Icon(
                  Icons.tune_rounded,
                  color: theme.colorScheme.primary,
                ),
                title: const Text(
                  'Manufacturer Configuration',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'KYC Policy (${business.kycPolicy.label}), Early-Payment Order Offer Discounts${authState.isRewardProgramAllowed ? ', & Rewards' : ''}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _mfgConfigLauncher.launch(context),
              ),
            ),
          ],
          if (canConnectUpstream) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.verified_user_outlined, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Aadhaar KYC',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        StatusBadge.kyc(authState.kycContext.kyc?.status),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      authState.kycContext.kyc != null
                          ? 'Aadhaar: ${authState.kycContext.kyc!.maskedAadhaar}'
                          : 'Policy: ${authState.kycContext.effectivePolicy.label}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (!authState.kycContext.isVerified) ...[
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonalIcon(
                          onPressed: () => _kycLauncher.launch(
                            context,
                            KycArgs(
                              policy: authState.kycContext.effectivePolicy,
                              existingKyc: authState.kycContext.kyc,
                            ),
                          ),
                          icon: const Icon(Icons.badge_outlined, size: 18),
                          label: Text(
                            authState.kycContext.kyc == null
                                ? 'Upload Aadhaar KYC'
                                : 'Update Aadhaar KYC',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _connectAnotherBusiness,
              icon: const Icon(Icons.add_link),
              label: Text(connectUpstreamLabel),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton.tonalIcon(
            onPressed: () =>
                context.read<AuthBloc>().add(const AppAuthSignOutRequested()),
            icon: const Icon(Icons.logout),
            label: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }
}

class _VisitingCardPreview extends StatelessWidget {
  const _VisitingCardPreview({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => launchExternalUrl(context, url),
      borderRadius: BorderRadius.circular(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  alignment: Alignment.center,
                  child: const Icon(Icons.broken_image_outlined),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EditMyPersonalDetailsSheet extends StatefulWidget {
  const _EditMyPersonalDetailsSheet({
    required this.profile,
    required this.businessRepo,
  });

  final UserProfile profile;
  final BusinessRepository businessRepo;

  @override
  State<_EditMyPersonalDetailsSheet> createState() =>
      _EditMyPersonalDetailsSheetState();
}

class _EditMyPersonalDetailsSheetState
    extends State<_EditMyPersonalDetailsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstCtrl;
  late final TextEditingController _lastCtrl;
  late final TextEditingController _nickCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _pincodeCtrl;
  DateTime? _birthDate;
  DateTime? _anniversaryDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _firstCtrl = TextEditingController(text: p.firstName);
    _lastCtrl = TextEditingController(text: p.lastName);
    _nickCtrl = TextEditingController(text: p.nickName ?? '');
    _mobileCtrl = TextEditingController(text: p.mobile);
    _addressCtrl = TextEditingController(text: p.address ?? '');
    _pincodeCtrl = TextEditingController(text: p.pincode ?? '');
    _birthDate = p.birthDate;
    _anniversaryDate = p.anniversaryDate;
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
    if (!_formKey.currentState!.validate() || _birthDate == null) return;
    setState(() => _saving = true);
    try {
      await widget.businessRepo.updateUserProfile(
        userId: widget.profile.id,
        firstName: _firstCtrl.text,
        lastName: _lastCtrl.text,
        nickName: _nickCtrl.text,
        mobile: _mobileCtrl.text,
        address: _addressCtrl.text,
        pincode: _pincodeCtrl.text,
        birthDate: _birthDate,
        anniversaryDate: _anniversaryDate,
        updateDates: true,
      );
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd MMM yyyy');
    final now = DateTime.now();

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Edit Personal Details',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _firstCtrl,
                inputFormatters: [TextInputRules.personNameFormatter],
                decoration: const InputDecoration(labelText: 'First Name *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _lastCtrl,
                inputFormatters: [TextInputRules.personNameFormatter],
                decoration: const InputDecoration(labelText: 'Last Name *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _nickCtrl,
                inputFormatters: [TextInputRules.personNameFormatter],
                decoration: const InputDecoration(
                  labelText: 'Nick Name (Optional)',
                ),
              ),
              const SizedBox(height: 10),
              FormField<DateTime>(
                initialValue: _birthDate,
                validator: (_) =>
                    _birthDate == null ? 'Birth date is required' : null,
                builder: (field) => InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _birthDate ?? DateTime(now.year - 28, 1, 1),
                      firstDate: DateTime(1930, 1, 1),
                      lastDate: now,
                    );
                    if (picked != null && mounted) {
                      setState(() => _birthDate = picked);
                      field.didChange(picked);
                    }
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Birth Date *',
                      prefixIcon: const Icon(Icons.cake_outlined),
                      errorText: field.errorText,
                    ),
                    child: Text(
                      _birthDate != null
                          ? dateFmt.format(_birthDate!)
                          : 'Select birth date',
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate:
                        _anniversaryDate ?? DateTime(now.year - 3, 1, 1),
                    firstDate: DateTime(1950, 1, 1),
                    lastDate: now,
                  );
                  if (picked != null && mounted) {
                    setState(() => _anniversaryDate = picked);
                  }
                },
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Anniversary Date (Optional)',
                    prefixIcon: const Icon(Icons.celebration_outlined),
                    suffixIcon: _anniversaryDate != null
                        ? IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () =>
                                setState(() => _anniversaryDate = null),
                          )
                        : null,
                  ),
                  child: Text(
                    _anniversaryDate != null
                        ? dateFmt.format(_anniversaryDate!)
                        : 'Select anniversary date',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Mobile *'),
                validator: (v) => (v == null || v.trim().length < 8)
                    ? 'Enter a valid mobile number'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _addressCtrl,
                maxLines: 2,
                inputFormatters: [TextInputRules.addressOrNotesFormatter],
                decoration: const InputDecoration(labelText: 'Address *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _pincodeCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: const InputDecoration(labelText: 'Pincode *'),
                validator: (v) => validatePincode(v, required: true),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving...' : 'Save Changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditMyBusinessDetailsSheet extends StatefulWidget {
  const _EditMyBusinessDetailsSheet({
    required this.business,
    required this.authRepo,
    required this.businessRepo,
    this.existingFrontUrl,
    this.existingBackUrl,
  });

  final Business business;
  final String? existingFrontUrl;
  final String? existingBackUrl;
  final AuthRepository authRepo;
  final BusinessRepository businessRepo;

  @override
  State<_EditMyBusinessDetailsSheet> createState() =>
      _EditMyBusinessDetailsSheetState();
}

class _EditMyBusinessDetailsSheetState
    extends State<_EditMyBusinessDetailsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _shortCtrl;
  late final TextEditingController _gstCtrl;
  late final TextEditingController _addrCtrl;
  late final TextEditingController _pinCtrl;
  CapturedGpsLocation? _gps;
  PickedCardPhoto? _frontCard;
  PickedCardPhoto? _backCard;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final b = widget.business;
    _nameCtrl = TextEditingController(text: b.businessName);
    _shortCtrl = TextEditingController(text: b.shortCode ?? '');
    _gstCtrl = TextEditingController(text: b.gstNumber ?? '');
    _addrCtrl = TextEditingController(text: b.address ?? '');
    _pinCtrl = TextEditingController(text: b.pincode ?? '');
    if (b.hasGpsLocation) {
      _gps = CapturedGpsLocation(
        latitude: b.latitude!,
        longitude: b.longitude!,
      );
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _shortCtrl.dispose();
    _gstCtrl.dispose();
    _addrCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      String? frontPath = widget.business.visitingCardFrontPath;
      String? backPath = widget.business.visitingCardBackPath;

      if (_frontCard != null) {
        frontPath = await widget.authRepo.uploadVisitingCardPhoto(
          bytes: _frontCard!.bytes,
          fileExtension: _frontCard!.extension,
          isFront: true,
        );
      }
      if (_backCard != null) {
        backPath = await widget.authRepo.uploadVisitingCardPhoto(
          bytes: _backCard!.bytes,
          fileExtension: _backCard!.extension,
          isFront: false,
        );
      }

      await widget.businessRepo.updateBusinessDetails(
        businessId: widget.business.id,
        businessName: _nameCtrl.text,
        address: _addrCtrl.text,
        pincode: _pinCtrl.text,
        shortCode: _shortCtrl.text,
        gstNumber: _gstCtrl.text,
        latitude: _gps?.latitude,
        longitude: _gps?.longitude,
        visitingCardFrontPath: frontPath,
        visitingCardBackPath: backPath,
      );
      if (mounted) Navigator.pop(context, true);
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Edit Business Details',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                inputFormatters: [
                  TextInputRules.businessOrProductNameFormatter,
                ],
                decoration: const InputDecoration(labelText: 'Business Name *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _shortCtrl,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  TextInputRules.alphanumericFormatter,
                  LengthLimitingTextInputFormatter(5),
                ],
                decoration: const InputDecoration(
                  labelText: 'Business Short Code * (3–5 chars)',
                ),
                validator: TextInputRules.validateBusinessShortCode,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _gstCtrl,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  TextInputRules.alphanumericFormatter,
                  LengthLimitingTextInputFormatter(15),
                ],
                decoration: const InputDecoration(labelText: 'GST Number *'),
                validator: TextInputRules.validateGstNumber,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _addrCtrl,
                maxLines: 2,
                inputFormatters: [TextInputRules.addressOrNotesFormatter],
                decoration: const InputDecoration(
                  labelText: 'Business Address *',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _pinCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: const InputDecoration(
                  labelText: 'Business Pincode *',
                ),
                validator: (v) => validatePincode(v, required: true),
              ),
              const SizedBox(height: 12),
              LocationCaptureField(
                location: _gps,
                onLocationCaptured: (loc) => setState(() => _gps = loc),
              ),
              const SizedBox(height: 12),
              VisitingCardUploadField(
                frontPhoto: _frontCard,
                backPhoto: _backCard,
                existingFrontUrl: widget.existingFrontUrl,
                existingBackUrl: widget.existingBackUrl,
                onFrontPicked: (p) => setState(() => _frontCard = p),
                onBackPicked: (p) => setState(() => _backCard = p),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving...' : 'Save Business Details'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
