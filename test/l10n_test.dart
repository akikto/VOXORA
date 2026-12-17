import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxora/models.dart';

Map<String, String> readTexts(String code) {
  final file = File('lib/l10n/app_$code.arb');
  final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return {
    for (final MapEntry(:key, :value) in data.entries)
      if (!key.startsWith('@')) key: value as String,
  };
}

Set<String?> placeholders(String text) =>
    RegExp(r'\{(\w+)\}').allMatches(text).map((m) => m.group(1)).toSet();

void main() {
  final bangla = readTexts('bn');

  for (final code in ['hi', 'en']) {
    final other = readTexts(code);

    test('$code has every text that Bangla has', () {
      expect(other.keys.toSet(), bangla.keys.toSet());
      for (final MapEntry(:key, :value) in other.entries) {
        expect(value.trim(), isNotEmpty, reason: key);
      }
    });

    test('$code uses the same placeholders', () {
      for (final MapEntry(:key, :value) in other.entries) {
        expect(placeholders(value), placeholders(bangla[key]!), reason: key);
      }
    });
  }

  test('no Bangla letters are left in Hindi or English', () {
    final bengaliLetters = RegExp('[ঀ-৿]');
    for (final code in ['hi', 'en']) {
      for (final MapEntry(:key, :value) in readTexts(code).entries) {
        expect(bengaliLetters.hasMatch(value), isFalse, reason: '$code $key');
      }
    }
  });

  test('the phone language is used, otherwise English', () {
    AppLanguage pick(String code) => AppLanguage.fromLocale(Locale(code));
    expect(pick('bn'), AppLanguage.bangla);
    expect(pick('hi'), AppLanguage.hindi);
    expect(pick('en'), AppLanguage.english);
    expect(pick('ta'), AppLanguage.english);
  });
}
