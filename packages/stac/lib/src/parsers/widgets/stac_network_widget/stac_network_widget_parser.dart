import 'package:material_ui/material_ui.dart';
import 'package:stac/src/framework/framework.dart';
import 'package:stac/src/framework/stac_load_defaults.dart';
import 'package:stac/src/parsers/core/stac_widget_parser.dart';
import 'package:stac_core/stac_core.dart';
import 'package:stac_framework/stac_framework.dart';

class StacNetworkWidgetParser extends StacParser<StacNetworkWidget> {
  const StacNetworkWidgetParser();

  @override
  String get type => WidgetType.networkWidget.name;

  @override
  StacNetworkWidget getModel(Map<String, dynamic> json) =>
      StacNetworkWidget.fromJson(json);

  @override
  Widget parse(BuildContext context, StacNetworkWidget model) {
    final loadingWidget = model.loadingWidget;
    final errorWidget = model.errorWidget;
    // Always part of a screen, so it never shows the app's full-page
    // loading and error UI.
    return Stac.fromNetwork(
      context: context,
      request: model.request,
      embedded: true,
      loadingWidget: loadingWidget == null
          ? null
          : (context) =>
                loadingWidget.parse(context) ?? const StacDefaultLoading(),
      errorWidget: errorWidget == null
          ? null
          : (context, error) =>
                errorWidget.parse(context) ?? const SizedBox.shrink(),
    );
  }
}
