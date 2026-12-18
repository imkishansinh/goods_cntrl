import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Displays a user's optional profile photo with clean initials / icon fallback.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.localImageBytes,
    this.radius = 22,
    this.fallbackIcon,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String name;
  final String? photoUrl;
  final Uint8List? localImageBytes;
  final double radius;
  final IconData? fallbackIcon;
  final Color? backgroundColor;
  final Color? foregroundColor;

  String _initials() {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _buildFallback(BuildContext context) {
    final theme = Theme.of(context);
    final fg = foregroundColor ?? theme.colorScheme.onPrimaryContainer;
    final initials = _initials();
    if (initials == '?' && fallbackIcon != null) {
      return Icon(fallbackIcon, size: radius, color: fg);
    }
    return Text(
      initials,
      style: TextStyle(
        color: fg,
        fontWeight: FontWeight.bold,
        fontSize: radius * 0.72,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = backgroundColor ?? theme.colorScheme.primaryContainer;
    final size = radius * 2;

    if (localImageBytes != null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: bg,
        backgroundImage: MemoryImage(localImageBytes!),
      );
    }

    final url = photoUrl?.trim();
    if (url != null && url.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: bg,
        child: ClipOval(
          child: Image.network(
            url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Center(child: _buildFallback(context)),
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return Center(child: _buildFallback(context));
            },
          ),
        ),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: bg,
      child: _buildFallback(context),
    );
  }
}

/// Interactive avatar with camera badge for selecting/updating/removing an optional profile photo.
class ProfilePhotoPicker extends StatelessWidget {
  const ProfilePhotoPicker({
    super.key,
    required this.name,
    this.photoUrl,
    this.localImageBytes,
    this.radius = 40,
    this.isUploading = false,
    required this.onPhotoPicked,
    this.onPhotoRemoved,
  });

  final String name;
  final String? photoUrl;
  final Uint8List? localImageBytes;
  final double radius;
  final bool isUploading;
  final Future<void> Function(Uint8List bytes, String fileExtension) onPhotoPicked;
  final Future<void> Function()? onPhotoRemoved;

  bool get _hasPhoto =>
      localImageBytes != null || (photoUrl != null && photoUrl!.trim().isNotEmpty);

  Future<void> _pickImage(BuildContext context, ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final parts = picked.name.split('.');
    final ext = parts.length > 1 ? parts.last.toLowerCase() : 'jpg';
    final safeExt = (ext == 'png' || ext == 'webp') ? ext : 'jpg';
    await onPhotoPicked(bytes, safeExt);
  }

  Future<void> _showOptions(BuildContext context) async {
    if (isUploading) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take Photo'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickImage(context, ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickImage(context, ImageSource.gallery);
              },
            ),
            if (_hasPhoto && onPhotoRemoved != null)
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  'Remove Photo',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onPhotoRemoved?.call();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: () => _showOptions(context),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          UserAvatar(
            name: name,
            photoUrl: photoUrl,
            localImageBytes: localImageBytes,
            radius: radius,
          ),
          if (isUploading)
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.black45,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            )
          else
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 2,
                  ),
                ),
                child: Icon(
                  Icons.camera_alt_outlined,
                  size: radius * 0.38,
                  color: theme.colorScheme.onPrimary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
