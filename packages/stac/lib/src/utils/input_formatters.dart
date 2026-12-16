import 'dart:math';

import 'package:flutter/services.dart';
import 'package:stac_logger/stac_logger.dart';

enum InputFormatterType {
  allow,
  deny,
  mask;

  TextInputFormatter format(String rule, {String? mask}) {
    try {
      switch (this) {
        case InputFormatterType.allow:
          return FilteringTextInputFormatter.allow(RegExp(rule));

        case InputFormatterType.deny:
          return FilteringTextInputFormatter.deny(RegExp(rule));

        case InputFormatterType.mask:
          return _StacMaskInputFormatter(mask: mask ?? '', rule: rule);
      }
    } catch (e) {
      Log.e(e);
      return FilteringTextInputFormatter.allow(RegExp(''));
    }
  }
}

class _StacMaskInputFormatter extends TextInputFormatter {
  _StacMaskInputFormatter({required this.mask, required String rule})
    : _allowed = RegExp('^${rule.isEmpty ? r'.' : rule}\$');

  final String mask;
  final RegExp _allowed;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (mask.isEmpty) return newValue;

    final raw = _unmask(newValue.text, oldValue.text);
    final buffer = StringBuffer();
    var rawIndex = 0;

    for (var maskIndex = 0; maskIndex < mask.length; maskIndex += 1) {
      final token = mask[maskIndex];
      if (token == '#') {
        if (rawIndex >= raw.length) break;
        buffer.write(raw[rawIndex]);
        rawIndex += 1;
      } else if (rawIndex < raw.length) {
        buffer.write(token);
      }
    }

    final text = buffer.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  bool _isAllowed(String character) => _allowed.hasMatch(character);

  /// Returns the characters of [text] that belong to the `#` tokens.
  ///
  /// [text] usually is the previous output [oldText] plus an edit, so it
  /// contains the literals of the [mask]. They are skipped where the mask has
  /// them, because the rule can accept them too, e.g. the `1` in `+1 ###`.
  String _unmask(String text, String oldText) {
    final buffer = StringBuffer();
    var textIndex = 0;

    for (final part in RegExp('#|[^#]+').allMatches(mask)) {
      if (part[0] != '#') {
        textIndex += _literalLength(
          part[0]!,
          text.substring(textIndex),
          wasInText: oldText.startsWith(
            part[0]!,
            min(part.start, oldText.length),
          ),
        );
        continue;
      }
      while (textIndex < text.length && !_isAllowed(text[textIndex])) {
        textIndex += 1;
      }
      if (textIndex == text.length) break;
      buffer.write(text[textIndex]);
      textIndex += 1;
    }
    // Input past the last `#` has no place in the mask, but it completes the
    // literals at its end.
    buffer.writeAll(text.substring(textIndex).split('').where(_isAllowed));

    return buffer.toString();
  }

  /// The number of characters at the start of [text] that are part of
  /// [literal].
  ///
  /// A match of only characters that the rule accepts can also be typed input:
  /// `9` is in `+91 `, but it can be the first typed digit. It counts only if
  /// it is the whole [literal] and the literal [wasInText] before the edit.
  int _literalLength(String literal, String text, {required bool wasInText}) {
    var length = 0;
    while (length < literal.length &&
        length < text.length &&
        literal[length] == text[length]) {
      length += 1;
    }
    final isLiteral =
        (length == literal.length && wasInText) ||
        literal
            .substring(0, length)
            .split('')
            .any((character) => !_isAllowed(character));
    return isLiteral ? length : 0;
  }
}
