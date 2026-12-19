import 'package:flutter/services.dart';

/// Centralized character allow-lists, input formatters, and validators for
/// textual inputs across GoodsCntrl.
abstract final class TextInputRules {
  /// Person names: letters, spaces, dot, apostrophe, hyphen.
  static final RegExp personNameAllowed = RegExp(r"[a-zA-Z .'-]");

  /// Business names and product names:
  /// letters, digits, spaces, and basic business punctuation.
  static final RegExp businessOrProductNameAllowed =
      RegExp(r'[a-zA-Z0-9 &.\-/()]');

  /// Product codes, finishing codes, and invite codes: alphanumeric, hyphen, underscore, slash.
  static final RegExp codeAllowed = RegExp(r'[a-zA-Z0-9\-_/]');

  /// Strict alphanumeric characters (used for Business Short Code and GSTIN).
  static final RegExp alphanumericAllowed = RegExp(r'[a-zA-Z0-9]');

  /// Product specifications (dimension, thickness):
  /// letters, digits, spaces, decimal, multiplication sign, slash, hyphen, quotes.
  static final RegExp specificationAllowed =
      RegExp(r'''[a-zA-Z0-9 .×/\-'"]''');

  /// Addresses, descriptions, order/payment notes, and KYC rejection reasons:
  /// letters, digits, whitespace/newlines, and standard punctuation.
  static final RegExp addressOrNotesAllowed =
      RegExp(r"""[a-zA-Z0-9 \n\r,.\-/#():'&%₹]""");

  static final RegExp _shortCodeRegex = RegExp(r'^[A-Z0-9]{3,5}$');
  static final RegExp _gstinRegex =
      RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$');
  static final RegExp _gstLenRegex = RegExp(r'^[A-Z0-9]{15}$');

  static TextInputFormatter get personNameFormatter =>
      FilteringTextInputFormatter.allow(personNameAllowed);

  static TextInputFormatter get businessOrProductNameFormatter =>
      FilteringTextInputFormatter.allow(businessOrProductNameAllowed);

  static TextInputFormatter get codeFormatter =>
      FilteringTextInputFormatter.allow(codeAllowed);

  static TextInputFormatter get alphanumericFormatter =>
      FilteringTextInputFormatter.allow(alphanumericAllowed);

  static TextInputFormatter get specificationFormatter =>
      FilteringTextInputFormatter.allow(specificationAllowed);

  static TextInputFormatter get addressOrNotesFormatter =>
      FilteringTextInputFormatter.allow(addressOrNotesAllowed);

  /// Returns `true` if every character in [value] matches [allowedPattern].
  static bool isValidText(String value, RegExp allowedPattern) {
    for (var i = 0; i < value.length; i++) {
      if (!allowedPattern.hasMatch(value[i])) {
        return false;
      }
    }
    return true;
  }

  /// Optional validator helper for [TextFormField]s.
  static String? validate(
    String? value, {
    required RegExp allowedPattern,
    String fieldName = 'This field',
    bool required = false,
  }) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return required ? '$fieldName is required' : null;
    }
    if (!isValidText(trimmed, allowedPattern)) {
      return '$fieldName contains unsupported characters';
    }
    return null;
  }

  /// Validates a mandatory 3 to 5 character alphanumeric Business Short Code.
  static String? validateBusinessShortCode(
    String? value, {
    bool required = true,
  }) {
    final normalized = (value ?? '').trim().toUpperCase();
    if (normalized.isEmpty) {
      return required ? 'Business short code is required' : null;
    }
    if (!_shortCodeRegex.hasMatch(normalized)) {
      return 'Enter 3 to 5 letters or numbers (e.g. LXP)';
    }
    return null;
  }

  /// Validates a 15-character Indian GSTIN number.
  static String? validateGstNumber(
    String? value, {
    bool required = true,
  }) {
    final normalized = (value ?? '').trim().toUpperCase();
    if (normalized.isEmpty) {
      return required ? 'GST number is required' : null;
    }
    if (!_gstLenRegex.hasMatch(normalized)) {
      return 'GST number must be 15 alphanumeric characters';
    }
    if (!_gstinRegex.hasMatch(normalized)) {
      return 'Enter a valid 15-character GSTIN (e.g. 24ABCDE1234F1Z5)';
    }
    return null;
  }
}
