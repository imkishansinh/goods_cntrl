import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

final _pincodeRegex = RegExp(r'^\d{6}$');

/// Validates a 6-digit numeric pincode.
String? validatePincode(String? value, {bool required = true}) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return required ? 'Pincode is required' : null;
  }
  if (!_pincodeRegex.hasMatch(trimmed)) {
    return 'Enter a valid 6-digit pincode';
  }
  return null;
}

/// Validates an optional http/https URL (e.g., product PDF reference URL).
String? validateOptionalHttpUrl(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      !(uri.scheme == 'http' || uri.scheme == 'https') ||
      uri.host.isEmpty) {
    return 'Enter a valid URL starting with http:// or https://';
  }
  return null;
}

/// Validates a mandatory public PDF link (such as a public Google Drive link).
String? validateRequiredPublicPdfUrl(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return 'Public Google Drive PDF link is required';
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      !(uri.scheme == 'http' || uri.scheme == 'https') ||
      uri.host.isEmpty) {
    return 'Enter a valid public link starting with https://';
  }
  return null;
}

/// Opens the system phone dialer for [mobile].
Future<void> launchPhoneCall(BuildContext context, String mobile) async {
  final cleaned = mobile.replaceAll(RegExp(r'[^\d+]'), '');
  if (cleaned.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No valid phone number available.')),
      );
    }
    return;
  }
  final uri = Uri(scheme: 'tel', path: cleaned);
  final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!launched && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not open dialer for $mobile')),
    );
  }
}

/// Opens an external HTTP/HTTPS URL (such as a product PDF reference).
Future<void> launchExternalUrl(BuildContext context, String rawUrl) async {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid reference URL.')),
      );
    }
    return;
  }
  final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!launched && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open link.')),
    );
  }
}
