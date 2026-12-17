import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goods_cntrl/core/utils/text_input_rules.dart';

String _applyFormatter(TextInputFormatter formatter, String input) {
  final result = formatter.formatEditUpdate(
    TextEditingValue.empty,
    TextEditingValue(text: input),
  );
  return result.text;
}

void main() {
  group('TextInputRules', () {
    test('personNameFormatter allows standard names and strips emojis/symbols/digits', () {
      expect(
        _applyFormatter(TextInputRules.personNameFormatter, "S. K. O'Brien-Patel"),
        "S. K. O'Brien-Patel",
      );
      expect(
        _applyFormatter(TextInputRules.personNameFormatter, '🔥Kishan★123@#'),
        'Kishan',
      );
    });

    test('businessOrProductNameFormatter allows business punctuation and strips emojis/symbols', () {
      expect(
        _applyFormatter(
          TextInputRules.businessOrProductNameFormatter,
          'KS Laminates & Ply (2026)',
        ),
        'KS Laminates & Ply (2026)',
      );
      expect(
        _applyFormatter(
          TextInputRules.businessOrProductNameFormatter,
          '✨Best Laminate🔥!@#',
        ),
        'Best Laminate',
      );
    });

    test('codeFormatter allows SKU/invite codes and strips spaces/symbols', () {
      expect(
        _applyFormatter(TextInputRules.codeFormatter, 'GC-2MDBH9'),
        'GC-2MDBH9',
      );
      expect(
        _applyFormatter(TextInputRules.codeFormatter, 'LAM_001/A @#🔥'),
        'LAM_001/A',
      );
    });

    test('specificationFormatter allows dimensions and thickness with units', () {
      expect(
        _applyFormatter(TextInputRules.specificationFormatter, '8×4 ft'),
        '8×4 ft',
      );
      expect(
        _applyFormatter(TextInputRules.specificationFormatter, '1.25 mm'),
        '1.25 mm',
      );
      expect(
        _applyFormatter(TextInputRules.specificationFormatter, '8×4 ft🔥@'),
        '8×4 ft',
      );
    });

    test('addressOrNotesFormatter allows addresses/notes/currency and strips emojis', () {
      expect(
        _applyFormatter(
          TextInputRules.addressOrNotesFormatter,
          'Plot #12, GIDC Phase-2 (Near Gate 3)\nPending ₹12,500',
        ),
        'Plot #12, GIDC Phase-2 (Near Gate 3)\nPending ₹12,500',
      );
      expect(
        _applyFormatter(
          TextInputRules.addressOrNotesFormatter,
          'Urgent delivery 🚀✨!!!',
        ),
        'Urgent delivery ',
      );
    });

    test('validate helper checks required and allowed pattern', () {
      expect(
        TextInputRules.validate(
          '',
          allowedPattern: TextInputRules.personNameAllowed,
          fieldName: 'First Name',
          required: true,
        ),
        'First Name is required',
      );
      expect(
        TextInputRules.validate(
          'Kishan 🔥',
          allowedPattern: TextInputRules.personNameAllowed,
          fieldName: 'First Name',
        ),
        'First Name contains unsupported characters',
      );
      expect(
        TextInputRules.validate(
          'Kishan Patel',
          allowedPattern: TextInputRules.personNameAllowed,
          fieldName: 'First Name',
          required: true,
        ),
        isNull,
      );
    });
  });
}
