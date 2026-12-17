import 'package:flutter/services.dart';

/// Centralized character allow-lists, input formatters, and validators for
/// textual inputs across GoodsCntrl.
///
/// Update the regex patterns here to adjust allowed characters app-wide.
abstract final class TextInputRules {
  /// Person names: letters, spaces, dot, apostrophe, hyphen.
  static final RegExp personNameAllowed = RegExp(r"[a-zA-Z .'-]");

  /// Business names, product names, and units:
  /// letters, digits, spaces, and basic business punctuation.
  static final RegExp businessOrProductNameAllowed =
      RegExp(r'[a-zA-Z0-9 &.\-/()]');

  /// SKUs and invite codes: alphanumeric, hyphen, underscore, slash.
  static final RegExp codeAllowed = RegExp(r'[a-zA-Z0-9\-_/]');

  /// Product specifications (dimension, thickness):
  /// letters, digits, spaces, decimal, multiplication sign, slash, hyphen, quotes.
  static final RegExp specificationAllowed =
      RegExp(r'''[a-zA-Z0-9 .×/\-'"]''');

  /// Addresses, descriptions, order/payment notes, and KYC rejection reasons:
  /// letters, digits, whitespace/newlines, and standard punctuation.
  static final RegExp addressOrNotesAllowed =
      RegExp(r"""[a-zA-Z0-9 \n\r,.\-/#():'&%₹]""");

  static TextInputFormatter get personNameFormatter =>
      FilteringTextInputFormatter.allow(personNameAllowed);

  static TextInputFormatter get businessOrProductNameFormatter =>
      FilteringTextInputFormatter.allow(businessOrProductNameAllowed);

  static TextInputFormatter get codeFormatter =>
      FilteringTextInputFormatter.allow(codeAllowed);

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
}
