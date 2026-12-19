import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class PickedCardPhoto {
  const PickedCardPhoto({
    required this.bytes,
    required this.extension,
  });

  final Uint8List bytes;
  final String extension;
}

class VisitingCardUploadField extends StatelessWidget {
  const VisitingCardUploadField({
    super.key,
    required this.frontPhoto,
    required this.backPhoto,
    required this.onFrontPicked,
    required this.onBackPicked,
    this.existingFrontUrl,
    this.existingBackUrl,
    this.isRequired = true,
  });

  final PickedCardPhoto? frontPhoto;
  final PickedCardPhoto? backPhoto;
  final String? existingFrontUrl;
  final String? existingBackUrl;
  final ValueChanged<PickedCardPhoto?> onFrontPicked;
  final ValueChanged<PickedCardPhoto?> onBackPicked;
  final bool isRequired;

  static final _picker = ImagePicker();

  Future<void> _pickSide(
    BuildContext context, {
    required bool isFront,
    required FormFieldState<bool> field,
  }) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: Text('Take ${isFront ? 'Front' : 'Back'} Photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final name = file.name.toLowerCase();
      final ext = name.endsWith('.png')
          ? 'png'
          : name.endsWith('.webp')
              ? 'webp'
              : 'jpg';
      final photo = PickedCardPhoto(bytes: bytes, extension: ext);
      if (isFront) {
        onFrontPicked(photo);
      } else {
        onBackPicked(photo);
      }
      field.didChange(true);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick photo: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return FormField<bool>(
      initialValue: false,
      validator: (_) {
        if (!isRequired) return null;
        final hasFront = frontPhoto != null ||
            (existingFrontUrl != null && existingFrontUrl!.isNotEmpty);
        final hasBack = backPhoto != null ||
            (existingBackUrl != null && existingBackUrl!.isNotEmpty);
        if (!hasFront || !hasBack) {
          return 'Both front and back visiting / marketing ID card photos are required';
        }
        return null;
      },
      builder: (field) {
        final hasError = field.hasError;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hasError
                      ? colorScheme.error
                      : colorScheme.outlineVariant,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.badge_outlined,
                        size: 20,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Marketing / Visiting ID Card${isRequired ? ' *' : ''}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Upload clear front and back photos of your business visiting card.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _CardSideTile(
                          label: 'Front Side *',
                          localBytes: frontPhoto?.bytes,
                          remoteUrl: existingFrontUrl,
                          onTap: () =>
                              _pickSide(context, isFront: true, field: field),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _CardSideTile(
                          label: 'Back Side *',
                          localBytes: backPhoto?.bytes,
                          remoteUrl: existingBackUrl,
                          onTap: () =>
                              _pickSide(context, isFront: false, field: field),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (hasError) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  field.errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _CardSideTile extends StatelessWidget {
  const _CardSideTile({
    required this.label,
    required this.onTap,
    this.localBytes,
    this.remoteUrl,
  });

  final String label;
  final Uint8List? localBytes;
  final String? remoteUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasImage =
        localBytes != null || (remoteUrl != null && remoteUrl!.isNotEmpty);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorScheme.outlineVariant),
          color: colorScheme.surface,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: localBytes != null
                  ? Image.memory(localBytes!, fit: BoxFit.cover)
                  : (remoteUrl != null && remoteUrl!.isNotEmpty)
                      ? Image.network(
                          remoteUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Center(
                            child: Icon(Icons.broken_image_outlined),
                          ),
                        )
                      : Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_a_photo_outlined,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Upload',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (hasImage)
                    Icon(
                      Icons.check_circle,
                      size: 15,
                      color: Colors.green.shade700,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
