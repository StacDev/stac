import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stac/src/parsers/widgets/stac_check_box/stac_check_box_parser.dart';
import 'package:stac/src/parsers/widgets/stac_form/stac_form_scope.dart';
import 'package:stac/src/parsers/widgets/stac_radio_group/stac_radio_group_parser.dart';
import 'package:stac/src/parsers/widgets/stac_slider/stac_slider_parser.dart';
import 'package:stac/src/parsers/widgets/stac_text_form_field/stac_text_form_field_parser.dart';
import 'package:stac_core/stac_core.dart';

const _missingScopeMessage = 'does not contain a StacFormScope';

/// Runs [body] and returns everything it printed, which is where
/// `Log.e` ends up in tests.
Future<String> _capturePrints(Future<void> Function() body) async {
  final lines = <String>[];
  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) => lines.add(line),
    ),
  );
  return lines.join('\n');
}

Widget _app(Widget Function(BuildContext context) builder) {
  return MaterialApp(
    home: Scaffold(body: Builder(builder: builder)),
  );
}

void main() {
  group('inputs outside of a form', () {
    final cases =
        <String, (Widget Function(BuildContext context), Finder finder)>{
          'checkBox': (
            (context) =>
                const StacCheckBoxParser().parse(context, const StacCheckBox()),
            find.byType(Checkbox),
          ),
          'slider': (
            (context) => const StacSliderParser().parse(
              context,
              const StacSlider(value: 0.5),
            ),
            find.byType(Slider),
          ),
          'radioGroup': (
            (context) => const StacRadioGroupParser().parse(
              context,
              const StacRadioGroup(),
            ),
            find.byType(RadioGroup<dynamic>),
          ),
          'textFormField': (
            (context) => const StacTextFormFieldParser().parse(
              context,
              const StacTextFormField(),
            ),
            find.byType(TextFormField),
          ),
        };

    for (final entry in cases.entries) {
      testWidgets('${entry.key} does not log a missing form error', (
        tester,
      ) async {
        final (builder, finder) = entry.value;

        final output = await _capturePrints(
          () => tester.pumpWidget(_app(builder)),
        );

        expect(finder, findsOneWidget);
        expect(output, isNot(contains(_missingScopeMessage)));
      });
    }
  });

  group('inputs inside of a form', () {
    testWidgets('checkBox registers its value in the form data', (
      tester,
    ) async {
      final formData = <String, dynamic>{};

      await tester.pumpWidget(
        _app(
          (context) => StacFormScope(
            formData: formData,
            formKey: GlobalKey<FormState>(),
            child: Builder(
              builder: (context) => const StacCheckBoxParser().parse(
                context,
                const StacCheckBox(id: 'agree', value: true),
              ),
            ),
          ),
        ),
      );

      expect(formData['agree'], isTrue);
    });
  });

  group('StacFormScope.maybeOf', () {
    testWidgets('returns null without logging when there is no form', (
      tester,
    ) async {
      StacFormScope? scope;

      final output = await _capturePrints(
        () => tester.pumpWidget(
          _app((context) {
            scope = StacFormScope.maybeOf(context);
            return const SizedBox();
          }),
        ),
      );

      expect(scope, isNull);
      expect(output, isNot(contains(_missingScopeMessage)));
    });

    testWidgets('returns the closest form scope', (tester) async {
      final formData = <String, dynamic>{};
      StacFormScope? scope;

      await tester.pumpWidget(
        _app(
          (context) => StacFormScope(
            formData: formData,
            formKey: GlobalKey<FormState>(),
            child: Builder(
              builder: (context) {
                scope = StacFormScope.maybeOf(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      expect(scope?.formData, same(formData));
    });
  });

  group('StacFormScope.of', () {
    testWidgets('still logs an error when there is no form', (tester) async {
      StacFormScope? scope;

      final output = await _capturePrints(
        () => tester.pumpWidget(
          _app((context) {
            scope = StacFormScope.of(context);
            return const SizedBox();
          }),
        ),
      );

      expect(scope, isNull);
      expect(output, contains(_missingScopeMessage));
    });
  });
}
