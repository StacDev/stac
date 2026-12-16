import 'package:flutter_test/flutter_test.dart';
import 'package:stac/src/utils/input_formatters.dart';

void main() {
  group('InputFormatterType.mask', () {
    test('applies separators and filters disallowed characters', () {
      final formatter = InputFormatterType.mask.format(
        r'\d',
        mask: '##/##/####',
      );

      final value = formatter.formatEditUpdate(
        TextEditingValue.empty,
        const TextEditingValue(text: '1a2345678'),
      );

      expect(value.text, '12/34/5678');
      expect(value.selection.baseOffset, value.text.length);
    });

    test('anchors rules so empty-substring matches are rejected', () {
      final formatter = InputFormatterType.mask.format(r'\d*', mask: '##/##');

      final value = formatter.formatEditUpdate(
        TextEditingValue.empty,
        const TextEditingValue(text: 'a1b2'),
      );

      expect(value.text, '12');
    });

    test('adds the literals at the end when more is typed', () {
      final formatter = InputFormatterType.mask.format(r'\d', mask: '(##)');

      String format(String text) => formatter
          .formatEditUpdate(
            TextEditingValue.empty,
            TextEditingValue(text: text),
          )
          .text;

      expect(format('(12'), '(12');
      expect(format('(123'), '(12)');
    });

    group('with literals that the rule accepts', () {
      TextEditingValue edit(
        String text, {
        required String mask,
        String oldText = '',
      }) {
        return InputFormatterType.mask
            .format(r'\d', mask: mask)
            .formatEditUpdate(
              TextEditingValue(text: oldText),
              TextEditingValue(text: text),
            );
      }

      /// The text after each of the [characters] is typed at the end.
      List<String> type(String characters, {required String mask}) {
        var text = '';
        return [
          for (final character in characters.split(''))
            text = edit('$text$character', mask: mask, oldText: text).text,
        ];
      }

      test('keeps the typed digits after a leading country code', () {
        expect(type('4155', mask: '+1 (###) ###-####'), [
          '+1 (4',
          '+1 (41',
          '+1 (415',
          '+1 (415) 5',
        ]);
      });

      test('keeps a first digit that is also in the country code', () {
        expect(type('9876', mask: '+91 #####-#####'), [
          '+91 9',
          '+91 98',
          '+91 987',
          '+91 9876',
        ]);
      });

      test('keeps the typed digits around a literal in the middle', () {
        expect(type('1226', mask: '##/20##').last, '12/2026');
      });

      test('keeps typed digits that are equal to a literal without '
          'separators', () {
        expect(type('1123', mask: '1###'), ['11', '111', '1112', '1112']);
        expect(type('1200', mask: '##0##'), ['1', '12', '1200', '12000']);
      });

      test('keeps a formatted value that is pasted or parsed again', () {
        const mask = '+1 (###) ###-####';
        expect(edit('+1 (415) 555-2671', mask: mask).text, '+1 (415) 555-2671');
        expect(edit('4155552671', mask: mask).text, '+1 (415) 555-2671');
      });

      test('removes digits one by one', () {
        const mask = '+1 (###) ###-####';
        String backspace(String text) => edit(
          text.substring(0, text.length - 1),
          mask: mask,
          oldText: text,
        ).text;

        expect(backspace('+1 (415) 5'), '+1 (415');
        expect(backspace('+1 (415'), '+1 (41');
        expect(backspace('+1 (4'), '');
      });
    });

    test('returns the new value when mask is empty', () {
      final formatter = InputFormatterType.mask.format(r'\d');
      const value = TextEditingValue(text: '123');

      expect(formatter.formatEditUpdate(TextEditingValue.empty, value), value);
    });
  });
}
