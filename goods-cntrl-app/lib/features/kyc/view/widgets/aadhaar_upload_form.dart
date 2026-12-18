import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/di/injection.dart';
import '../../../../core/config/env.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/utils/external_launcher.dart';
import '../../../../data/repositories/kyc_repository.dart';
import '../../../../domain/enums/app_enums.dart';
import '../../../../domain/models/kyc.dart';

class AadhaarUploadForm extends StatefulWidget {
  const AadhaarUploadForm({
    super.key,
    required this.onSubmitted,
    this.existingKyc,
    this.submitLabel = 'Submit KYC',
    this.secondaryAction,
  });

  final VoidCallback onSubmitted;
  final UserKycModel? existingKyc;
  final String submitLabel;
  final Widget? secondaryAction;

  @override
  State<AadhaarUploadForm> createState() => _AadhaarUploadFormState();
}

class _AadhaarUploadFormState extends State<AadhaarUploadForm> {
  static const _maxPdfBytes = 5 * 1024 * 1024; // 5 MB

  final _formKey = GlobalKey<FormState>();
  final _aadhaarCtrl = TextEditingController();
  final _imagePicker = ImagePicker();
  final _kycRepo = getIt<KycRepository>();

  KycDocumentType _mode = KycDocumentType.aadhaarImage;
  Uint8List? _frontBytes;
  String? _frontExt;
  Uint8List? _backBytes;
  String? _backExt;
  Uint8List? _pdfBytes;
  String? _pdfFileName;

  String? _existingFrontPath;
  String? _existingFrontUrl;
  String? _existingBackPath;
  String? _existingBackUrl;
  String? _existingPdfPath;
  String? _existingPdfUrl;
  bool _loadingExistingDocs = false;

  bool _consentAccepted = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingKyc;
    if (existing != null) {
      _aadhaarCtrl.text = existing.formattedAadhaar;
      _mode = existing.documentType;
      _existingFrontPath = existing.frontStoragePath;
      _existingBackPath = existing.backStoragePath;
      _existingPdfPath = existing.pdfStoragePath;
      _loadExistingSignedUrls(existing);
    }
  }

  Future<void> _loadExistingSignedUrls(UserKycModel existing) async {
    if (existing.frontStoragePath == null &&
        existing.backStoragePath == null &&
        existing.pdfStoragePath == null) {
      return;
    }
    setState(() => _loadingExistingDocs = true);
    try {
      String? frontUrl;
      String? backUrl;
      String? pdfUrl;
      if (existing.frontStoragePath != null) {
        frontUrl = await _kycRepo.createSignedDocumentUrl(
          existing.frontStoragePath!,
        );
      }
      if (existing.backStoragePath != null) {
        backUrl = await _kycRepo.createSignedDocumentUrl(
          existing.backStoragePath!,
        );
      }
      if (existing.pdfStoragePath != null) {
        pdfUrl = await _kycRepo.createSignedDocumentUrl(
          existing.pdfStoragePath!,
        );
      }
      if (mounted) {
        setState(() {
          _existingFrontUrl = frontUrl;
          _existingBackUrl = backUrl;
          _existingPdfUrl = pdfUrl;
        });
      }
    } catch (_) {
      // Ignore transient signed URL errors; user can still pick new files.
    } finally {
      if (mounted) setState(() => _loadingExistingDocs = false);
    }
  }

  @override
  void dispose() {
    _aadhaarCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage({required bool isFront}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take Photo (Camera)'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      final name = picked.name.toLowerCase();
      final ext = name.endsWith('.png')
          ? 'png'
          : name.endsWith('.webp')
              ? 'webp'
              : 'jpg';
      if (mounted) {
        setState(() {
          if (isFront) {
            _frontBytes = bytes;
            _frontExt = ext;
          } else {
            _backBytes = bytes;
            _backExt = ext;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
    }
  }

  Future<void> _pickPdf() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (files.isEmpty || !mounted) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not read the selected PDF file.')),
        );
        return;
      }
      if (bytes.length > _maxPdfBytes) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF must be 5 MB or smaller.')),
        );
        return;
      }
      setState(() {
        _pdfBytes = bytes;
        _pdfFileName = file.name;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick PDF: $e')),
        );
      }
    }
  }

  String _formatSize(int byteCount) {
    if (byteCount < 1024) return '$byteCount B';
    if (byteCount < 1024 * 1024) {
      return '${(byteCount / 1024).toStringAsFixed(0)} KB';
    }
    return '${(byteCount / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_mode == KycDocumentType.aadhaarImage) {
      final hasFront = _frontBytes != null || _existingFrontPath != null;
      final hasBack = _backBytes != null || _existingBackPath != null;
      if (!hasFront || !hasBack) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please upload both Front and Back photos of your Aadhaar card.'),
          ),
        );
        return;
      }
    } else {
      final hasPdf = _pdfBytes != null || _existingPdfPath != null;
      if (!hasPdf) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select your Aadhaar PDF file.')),
        );
        return;
      }
    }

    if (!_consentAccepted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please accept the KYC consent checkbox before submitting.'),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final aadhaar = _aadhaarCtrl.text.replaceAll(RegExp(r'\D'), '');
      if (_mode == KycDocumentType.aadhaarImage) {
        await _kycRepo.submitAadhaarImages(
          aadhaarNumber: aadhaar,
          frontBytes: _frontBytes,
          frontExt: _frontExt,
          existingFrontPath: _existingFrontPath,
          backBytes: _backBytes,
          backExt: _backExt,
          existingBackPath: _existingBackPath,
        );
      } else {
        await _kycRepo.submitAadhaarPdf(
          aadhaarNumber: aadhaar,
          pdfBytes: _pdfBytes,
          existingPdfPath: _existingPdfPath,
        );
      }
      if (mounted) {
        widget.onSubmitted();
      }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _aadhaarCtrl,
            keyboardType: TextInputType.number,
            maxLength: 14,
            inputFormatters: [
              _AadhaarNumberInputFormatter(),
            ],
            decoration: const InputDecoration(
              labelText: '12-Digit Aadhaar Number *',
              hintText: '7612 XXXX XXXX',
              prefixIcon: Icon(Icons.badge_outlined),
              counterText: '',
            ),
            validator: (value) {
              final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
              if (digits.isEmpty) return 'Aadhaar number is required';
              if (!RegExp(r'^\d{12}$').hasMatch(digits)) {
                return 'Enter a valid 12-digit Aadhaar number';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          Text(
            'Upload Aadhaar Document',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<KycDocumentType>(
            segments: const [
              ButtonSegment(
                value: KycDocumentType.aadhaarImage,
                icon: Icon(Icons.photo_camera_outlined),
                label: Text('Photo (Front & Back)'),
              ),
              ButtonSegment(
                value: KycDocumentType.aadhaarPdf,
                icon: Icon(Icons.picture_as_pdf_outlined),
                label: Text('Aadhaar PDF'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: _submitting
                ? null
                : (selection) => setState(() => _mode = selection.first),
          ),
          const SizedBox(height: 16),
          if (_mode == KycDocumentType.aadhaarImage) ...[
            _IdCardPhotoSlot(
              title: 'Aadhaar Front Side *',
              subtitle: 'Photo, Name & Aadhaar Number side',
              bytes: _frontBytes,
              existingUrl: _existingFrontUrl,
              isLoadingExisting: _loadingExistingDocs && _existingFrontPath != null,
              disabled: _submitting,
              onTap: () => _pickImage(isFront: true),
              onRemove: () => setState(() {
                _frontBytes = null;
                _frontExt = null;
                _existingFrontPath = null;
                _existingFrontUrl = null;
              }),
            ),
            const SizedBox(height: 12),
            _IdCardPhotoSlot(
              title: 'Aadhaar Back Side *',
              subtitle: 'Address & QR Code side',
              bytes: _backBytes,
              existingUrl: _existingBackUrl,
              isLoadingExisting: _loadingExistingDocs && _existingBackPath != null,
              disabled: _submitting,
              onTap: () => _pickImage(isFront: false),
              onRemove: () => setState(() {
                _backBytes = null;
                _backExt = null;
                _existingBackPath = null;
                _existingBackUrl = null;
              }),
            ),
          ] else ...[
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _submitting ? null : _pickPdf,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: _pdfBytes != null
                      ? Row(
                          children: [
                            Icon(
                              Icons.picture_as_pdf,
                              size: 36,
                              color: colorScheme.error,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _pdfFileName ?? 'aadhaar.pdf',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    _formatSize(_pdfBytes!.length),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove PDF',
                              icon: const Icon(Icons.close),
                              onPressed: _submitting
                                  ? null
                                  : () => setState(() {
                                        _pdfBytes = null;
                                        _pdfFileName = null;
                                      }),
                            ),
                          ],
                        )
                      : _existingPdfPath != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.picture_as_pdf,
                                      size: 36,
                                      color: colorScheme.error,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Uploaded Aadhaar PDF',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            'Previously submitted document',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Remove PDF',
                                      icon: const Icon(Icons.close),
                                      onPressed: _submitting
                                          ? null
                                          : () => setState(() {
                                                _existingPdfPath = null;
                                                _existingPdfUrl = null;
                                              }),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    if (_existingPdfUrl != null)
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () => launchExternalUrl(
                                            context,
                                            _existingPdfUrl!,
                                          ),
                                          icon: const Icon(
                                            Icons.open_in_new,
                                            size: 18,
                                          ),
                                          label: const Text('View PDF'),
                                        ),
                                      ),
                                    if (_existingPdfUrl != null)
                                      const SizedBox(width: 8),
                                    Expanded(
                                      child: FilledButton.tonalIcon(
                                        onPressed: _submitting ? null : _pickPdf,
                                        icon: const Icon(
                                          Icons.upload_file_outlined,
                                          size: 18,
                                        ),
                                        label: const Text('Replace PDF'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                Icon(
                                  Icons.upload_file_outlined,
                                  size: 40,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Select e-Aadhaar PDF *',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'PDF file up to 5 MB',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Tip: If your e-Aadhaar PDF is password-protected, please upload an unlocked PDF or use the Photo (Front & Back) option.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CheckboxListTile(
                  value: _consentAccepted,
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _consentAccepted = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    'I consent to share my Aadhaar number and document with my connected Manufacturer(s) strictly for identity verification.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () =>
                        launchExternalUrl(context, Env.kycConsentUrl),
                    icon: const Icon(Icons.info_outline, size: 18),
                    label: const Text(
                      'Why do we need this? Read KYC Privacy & Consent Policy',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.submitLabel),
          ),
          if (widget.secondaryAction != null) ...[
            const SizedBox(height: 10),
            widget.secondaryAction!,
          ],
        ],
      ),
    );
  }
}

class _AadhaarNumberInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final rawSelection = newValue.selection.end.clamp(0, newValue.text.length);
    var digitsBeforeCursor = 0;
    for (var i = 0; i < rawSelection; i++) {
      final code = newValue.text.codeUnitAt(i);
      if (code >= 48 && code <= 57) digitsBeforeCursor++;
    }

    final digitsOnly = newValue.text.replaceAll(RegExp(r'\D'), '');
    final clampedDigits =
        digitsOnly.length > 12 ? digitsOnly.substring(0, 12) : digitsOnly;
    final clampedCursorDigits = digitsBeforeCursor.clamp(0, clampedDigits.length);

    final buffer = StringBuffer();
    var cursorOffset = 0;
    for (var i = 0; i < clampedDigits.length; i++) {
      if (i > 0 && i % 4 == 0) {
        buffer.write(' ');
      }
      buffer.write(clampedDigits[i]);
      if (i + 1 == clampedCursorDigits) {
        cursorOffset = buffer.length;
      }
    }

    final formatted = buffer.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: clampedCursorDigits == 0 ? 0 : cursorOffset,
      ),
    );
  }
}

class _IdCardPhotoSlot extends StatelessWidget {
  const _IdCardPhotoSlot({
    required this.title,
    required this.subtitle,
    required this.bytes,
    required this.disabled,
    required this.onTap,
    required this.onRemove,
    this.existingUrl,
    this.isLoadingExisting = false,
  });

  final String title;
  final String subtitle;
  final Uint8List? bytes;
  final String? existingUrl;
  final bool isLoadingExisting;
  final bool disabled;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasImage = bytes != null || existingUrl != null;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled ? null : onTap,
        child: AspectRatio(
          aspectRatio: 16 / 10,
          child: isLoadingExisting && !hasImage
              ? const Center(child: CircularProgressIndicator())
              : !hasImage
                  ? Container(
                      padding: const EdgeInsets.all(16),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            size: 32,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tap to capture or choose photo',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        if (bytes != null)
                          Image.memory(bytes!, fit: BoxFit.cover)
                        else
                          Image.network(
                            existingUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: colorScheme.surfaceContainerHighest,
                              alignment: Alignment.center,
                              child: const Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              title.replaceAll(' *', ''),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Row(
                            children: [
                              IconButton.filled(
                                tooltip: 'Retake / Replace',
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.black54,
                                  foregroundColor: Colors.white,
                                ),
                                icon: const Icon(Icons.edit, size: 18),
                                onPressed: disabled ? null : onTap,
                              ),
                              const SizedBox(width: 6),
                              IconButton.filled(
                                tooltip: 'Remove',
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.black54,
                                  foregroundColor: Colors.white,
                                ),
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: disabled ? null : onRemove,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}
