import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:stac_logger/stac_logger.dart';

class StacFormScope extends InheritedWidget {
  const StacFormScope({
    super.key,
    required super.child,
    required this.formData,
    required this.formKey,
  });

  final Map<String, dynamic> formData;
  final GlobalKey<FormState> formKey;

  /// The closest [StacFormScope] above [context], or null if there is none.
  ///
  /// Use this for inputs that work with or without a form. It does not log.
  static StacFormScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<StacFormScope>();
  }

  /// The closest [StacFormScope] above [context].
  ///
  /// Logs an error and returns null if there is none. Use it where a form is
  /// required, and [maybeOf] where it is optional.
  static StacFormScope? of(BuildContext context) {
    final StacFormScope? result = maybeOf(context);

    if (result != null) {
      return result;
    } else {
      Log.e(
        "StacFormScope.of() called with a context that does not contain a StacFormScope.",
      );
      return null;
    }
  }

  @override
  bool updateShouldNotify(covariant InheritedWidget oldWidget) {
    return oldWidget.child != child;
  }
}
