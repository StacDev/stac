import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stac/src/framework/stac_error.dart';
import 'package:stac/src/framework/stac_load_error.dart';
import 'package:stac/src/framework/stac_load_view.dart';
import 'package:stac/src/framework/stac_service.dart';
import 'package:stac/src/models/stac_cache_config.dart';
import 'package:stac/src/models/stac_state_config.dart';
import 'package:stac/src/services/stac_cloud.dart';
import 'package:stac_core/actions/network_request/stac_network_request.dart';
import 'package:stac_core/core/stac_options.dart';
import 'package:stac_framework/stac_framework.dart';

/// Builder function for displaying errors in Stac widgets.
///
/// Called when a Stac widget encounters an error during loading or parsing.
typedef ErrorWidgetBuilder =
    Widget Function(BuildContext context, dynamic error);

/// Builder function for displaying loading states in Stac widgets.
///
/// Called while a Stac widget is fetching data from the network or cache.
typedef LoadingWidgetBuilder = Widget Function(BuildContext context);

/// Global parse-error widget builder for Stac.
///
/// Allows apps to provide a custom widget when parsing a Stac widget/action
/// fails. The builder receives useful context like the widget/action type,
/// original JSON and stack trace (when available).
///
/// Example:
/// ```dart
/// Stac.initialize(
///   errorWidgetBuilder: (context, errorDetails) {
///     return Text('Error in ${errorDetails.type}: ${errorDetails.error}');
///   },
/// );
/// ```
typedef StacErrorWidgetBuilder =
    Widget Function(BuildContext context, StacError errorDetails);

/// Builder for the error UI of a screen that failed to load.
///
/// [error] says why, and [retry] loads the screen again.
///
/// Example:
/// ```dart
/// Stac.initialize(
///   errorBuilder: (context, error, retry) => Center(
///     child: TextButton(onPressed: retry, child: const Text('Try again')),
///   ),
/// );
/// ```
typedef StacLoadErrorBuilder =
    Widget Function(
      BuildContext context,
      StacLoadError error,
      VoidCallback retry,
    );

/// Callback that reports Stac's errors, such as to a crash reporter.
///
/// It gets a [StacLoadError] for a screen, theme or other Stac JSON that
/// failed to load, and a [StacError] for a widget or action that failed to
/// parse or has an unknown type.
typedef StacErrorCallback = void Function(StacError error);

/// The main entry point for rendering Server-Driven UI from Stac Cloud.
///
/// [Stac] is a widget that fetches screen definitions from Stac Cloud
/// and renders them as Flutter widgets. It supports intelligent caching,
/// offline access, and background updates.
///
/// ## Basic Usage
///
/// ```dart
/// // First, initialize Stac in your app's main function
/// void main() async {
///   WidgetsFlutterBinding.ensureInitialized();
///   await Stac.initialize(
///     options: StacOptions(projectId: 'your-project-id'),
///   );
///   runApp(MyApp());
/// }
///
/// // Then use Stac widget to render server-driven screens
/// Stac(routeName: '/home')
/// ```
///
/// ## Caching
///
/// By default, Stac uses a network-first caching strategy that always
/// fetches the latest content, falling back to cache when offline.
/// Configure caching globally during initialization:
///
/// ```dart
/// await Stac.initialize(
///   options: StacOptions(projectId: 'your-project-id'),
///   cacheConfig: StacCacheConfig(
///     strategy: StacCacheStrategy.cacheFirst,
///     maxAge: Duration(hours: 24),
///   ),
/// );
/// ```
///
/// ## Loading and Error Screens
///
/// Set the loading and error UI of every screen once, in [Stac.initialize].
/// The error UI gets a [StacLoadError] that says why the screen failed to
/// load, and a callback that loads it again:
///
/// ```dart
/// await Stac.initialize(
///   options: StacOptions(projectId: 'your-project-id'),
///   loadingBuilder: (context) =>
///       const Center(child: CircularProgressIndicator()),
///   errorBuilder: (context, error, retry) => Center(
///     child: TextButton(onPressed: retry, child: const Text('Try again')),
///   ),
/// );
/// ```
///
/// Or give one screen its own:
///
/// ```dart
/// Stac(
///   routeName: '/home',
///   loadingWidget: Center(child: CircularProgressIndicator()),
///   errorWidget: Center(child: Text('Failed to load')),
/// )
/// ```
///
/// Without either, debug builds show why the screen failed to load and what
/// to check, and release builds show a refresh button.
///
/// ## Inside a Native Screen
///
/// For a Stac widget that's part of a native screen, such as a banner, pass
/// `embedded: true`:
///
/// ```dart
/// Column(
///   children: [
///     const Header(),
///     Stac(routeName: 'promo_banner', embedded: true),
///     const Footer(),
///   ],
/// )
/// ```
///
/// It shows a small spinner while it loads, and never uses the app-wide
/// builders. If it fails to load, debug builds show why in its place, and
/// release builds show nothing.
///
/// ## Static Methods
///
/// Stac also provides static methods for rendering widgets from various sources:
/// - [fromJson] - Render from a JSON map
/// - [fromAssets] - Render from a local asset file
/// - [fromNetwork] - Render from a custom network request
///
/// See also:
/// - [StacCacheConfig] for cache configuration options
/// - [StacOptions] for initialization options
class Stac extends StatelessWidget {
  /// Creates a Stac widget that renders a screen from Stac Cloud.
  ///
  /// The [routeName] identifies which screen to fetch from the cloud.
  /// This should match the screen name configured in your Stac Cloud project.
  ///
  /// Optionally provide [loadingWidget] and [errorWidget] to customize
  /// the loading and error states. If not provided, defaults are used.
  /// Pass [embedded] for a widget that's part of a native screen.
  ///
  /// Cache behavior is configured globally via [Stac.initialize].
  const Stac({
    super.key,
    required this.routeName,
    this.loadingWidget,
    this.errorWidget,
    this.embedded = false,
  });

  /// The route name identifying the screen to fetch from Stac Cloud.
  ///
  /// This should match the screen name configured in your Stac Cloud project.
  /// For example: `/home`, `/profile`, `/settings`.
  ///
  /// The screen is fetched when the widget is first built, and again only
  /// when [routeName] changes, so a rebuild keeps the screen and its state.
  /// To fetch it again, give the widget a new [key].
  final String routeName;

  /// Widget to display while the screen is loading.
  ///
  /// If `null`, the `loadingBuilder` passed to [Stac.initialize] is used, or
  /// else a centered [CircularProgressIndicator]. An [embedded] widget skips
  /// the `loadingBuilder`.
  final Widget? loadingWidget;

  /// Widget to display when the screen fails to load.
  ///
  /// If `null`, the `errorBuilder` passed to [Stac.initialize] is used.
  /// Without one, debug builds show why the screen failed to load and what
  /// to check, and release builds show a refresh button. An [embedded]
  /// widget skips the `errorBuilder`, and in release builds shows nothing.
  final Widget? errorWidget;

  /// Whether this widget is part of a native screen, such as a banner in a
  /// [Column], rather than a whole screen.
  ///
  /// An embedded widget never uses the `loadingBuilder` and `errorBuilder`
  /// passed to [Stac.initialize], so a full-page design never shows up in
  /// its place. While it loads, it shows [loadingWidget] or a small spinner.
  /// If it fails to load, it shows [errorWidget], or else why it failed in
  /// debug builds and nothing in release builds.
  ///
  /// Defaults to `false`.
  final bool embedded;

  /// Initializes Stac with the provided configuration.
  ///
  /// This must be called before using any Stac widgets, typically in
  /// your app's `main` function after `WidgetsFlutterBinding.ensureInitialized()`.
  ///
  /// ## Parameters
  ///
  /// - [options]: Configuration containing your Stac Cloud project ID.
  ///   Required for fetching screens from Stac Cloud.
  ///
  /// - [parsers]: Custom widget parsers for extending Stac with custom widgets.
  ///   These are merged with the built-in parsers.
  ///
  /// - [actionParsers]: Custom action parsers for extending Stac with custom actions.
  ///   These are merged with the built-in action parsers.
  ///
  /// - [dio]: Custom Dio instance for network requests. If not provided,
  ///   a default instance is used. Its headers and interceptors apply to
  ///   every request it sends, and a request's own `headers` are added on
  ///   top, replacing any with the same name.
  ///
  /// - [override]: If `true`, allows re-initialization. Useful for testing.
  ///   Defaults to `false`.
  ///
  /// - [showErrorWidgets]: If `true`, shows error widgets when parsing fails.
  ///   If `false`, errors are silent. Defaults to `true`.
  ///
  /// - [logStackTraces]: If `true`, logs stack traces for debugging.
  ///   Defaults to `true`.
  ///
  /// - [errorWidgetBuilder]: Custom builder for the error widgets that debug
  ///   builds show when a widget or action fails to parse. Screens that fail
  ///   to load use [errorBuilder].
  ///
  /// - [loadingBuilder]: The loading UI of every screen that loads without
  ///   its own `loadingWidget`, including screens opened by the `navigate`,
  ///   `showDialog` and `showModalBottomSheet` actions. Defaults to a
  ///   centered [CircularProgressIndicator]. [embedded] widgets and
  ///   `networkWidget`s don't use it.
  ///
  /// - [errorBuilder]: The error UI of every screen that fails to load
  ///   without its own `errorWidget`. It gets a [StacLoadError] that says
  ///   why, and a callback that loads the screen again. Without it, debug
  ///   builds show why the screen failed to load and what to check, and
  ///   release builds show a refresh button. [embedded] widgets and
  ///   `networkWidget`s don't use it, and in release builds they show
  ///   nothing when they fail.
  ///
  /// - [onError]: Reports errors in every build mode, such as to a crash
  ///   reporter. It gets a [StacLoadError] once for each failed load, and a
  ///   [StacError] each time a widget or action fails to parse or has an
  ///   unknown type, so a broken widget is reported each time it rebuilds.
  ///   A load that falls back to the cache hasn't failed, so it isn't
  ///   reported. It never runs while widgets build, so it can call
  ///   `setState`.
  ///
  /// - [cacheConfig]: Global cache configuration for all Stac widgets and
  ///   StacCloud calls. Defaults to networkFirst strategy if not provided.
  ///
  /// - [state]: Initial registry values, and the keys whose values are kept
  ///   across app restarts. See [StacStateConfig].
  ///
  /// ## Example
  ///
  /// ```dart
  /// void main() async {
  ///   WidgetsFlutterBinding.ensureInitialized();
  ///   await Stac.initialize(
  ///     options: StacOptions(projectId: 'your-project-id'),
  ///     parsers: [MyCustomWidgetParser()],
  ///     actionParsers: [MyCustomActionParser()],
  ///     onError: (error) => FirebaseCrashlytics.instance.recordError(
  ///       error.error,
  ///       error.stackTrace,
  ///       reason: error.toString(),
  ///     ),
  ///   );
  ///   runApp(MyApp());
  /// }
  /// ```
  static Future<void> initialize({
    StacOptions? options,
    List<StacParser> parsers = const [],
    List<StacActionParser> actionParsers = const [],
    Dio? dio,
    bool override = false,
    bool showErrorWidgets = true,
    bool logStackTraces = true,
    StacErrorWidgetBuilder? errorWidgetBuilder,
    StacCacheConfig? cacheConfig,
    StacStateConfig? state,
    LoadingWidgetBuilder? loadingBuilder,
    StacLoadErrorBuilder? errorBuilder,
    StacErrorCallback? onError,
  }) async {
    return StacService.initialize(
      options: options,
      parsers: parsers,
      actionParsers: actionParsers,
      dio: dio,
      override: override,
      showErrorWidgets: showErrorWidgets,
      logStackTraces: logStackTraces,
      errorWidgetBuilder: errorWidgetBuilder,
      cacheConfig: cacheConfig,
      state: state,
      loadingBuilder: loadingBuilder,
      errorBuilder: errorBuilder,
      onError: onError,
    );
  }

  @override
  Widget build(BuildContext context) {
    return _StacView(
      routeName: routeName,
      loadingWidget: loadingWidget,
      errorWidget: errorWidget,
      embedded: embedded,
    );
  }

  /// Converts a JSON map to a Flutter widget.
  ///
  /// Use this method to render a Stac widget definition that you already
  /// have as a JSON map (e.g., from a local file or custom API).
  ///
  /// Returns `null` if the JSON is `null` or cannot be parsed.
  ///
  /// ## Example
  ///
  /// ```dart
  /// final json = {
  ///   'type': 'text',
  ///   'data': 'Hello, World!',
  /// };
  /// final widget = Stac.fromJson(json, context);
  /// ```
  static Widget? fromJson(Map<String, dynamic>? json, BuildContext context) {
    return StacService.fromJson(json, context);
  }

  /// Loads and renders a Stac widget from a local asset file.
  ///
  /// The [assetPath] should point to a JSON file in your assets folder
  /// containing a valid Stac widget definition.
  ///
  /// While the asset loads, this shows [loadingWidget], or else the
  /// `loadingBuilder` passed to [Stac.initialize], or else a spinner. If it
  /// fails to load, it shows [errorWidget], whose `error` is a
  /// [StacLoadError], or else the `errorBuilder` passed to [Stac.initialize],
  /// or else Stac's default. Pass [embedded] for a widget that's part of a
  /// native screen, as for [Stac.embedded].
  ///
  /// ## Example
  ///
  /// ```dart
  /// Stac.fromAssets(
  ///   'assets/screens/home.json',
  ///   loadingWidget: (context) => CircularProgressIndicator(),
  ///   errorWidget: (context, error) => Text('Error: $error'),
  /// )
  /// ```
  static Widget fromAssets(
    String assetPath, {
    LoadingWidgetBuilder? loadingWidget,
    ErrorWidgetBuilder? errorWidget,
    bool embedded = false,
  }) {
    return StacService.fromAssets(
      assetPath,
      loadingWidget: loadingWidget,
      errorWidget: errorWidget,
      embedded: embedded,
    );
  }

  /// Loads and renders a Stac widget from a custom network request.
  ///
  /// Use this when you need to fetch Stac widget definitions from your
  /// own API instead of Stac Cloud.
  ///
  /// The [request] defines the network request configuration including
  /// URL, method, headers, and body.
  ///
  /// Placeholders in the request are filled when this is called, and the
  /// request is sent when the returned widget is first built. A rebuild sends
  /// it again only when the filled request changes, such as a new URL or a
  /// new value for a placeholder in it. Actions in a POST body run only when
  /// the request is sent, so they don't make a rebuild send it again.
  ///
  /// While the request loads, this shows [loadingWidget], or else the
  /// `loadingBuilder` passed to [Stac.initialize], or else a spinner. If it
  /// fails, it shows [errorWidget], whose `error` is a [StacLoadError], or
  /// else the `errorBuilder` passed to [Stac.initialize], or else Stac's
  /// default. A response that isn't a JSON object fails too. Pass [embedded]
  /// for a widget that's part of a native screen, as for [Stac.embedded].
  ///
  /// ## Example
  ///
  /// ```dart
  /// Stac.fromNetwork(
  ///   context: context,
  ///   request: StacNetworkRequest(
  ///     url: 'https://api.example.com/screens/home',
  ///     method: 'GET',
  ///   ),
  ///   loadingWidget: (context) => CircularProgressIndicator(),
  /// )
  /// ```
  static Widget fromNetwork({
    required BuildContext context,
    required StacNetworkRequest request,
    LoadingWidgetBuilder? loadingWidget,
    ErrorWidgetBuilder? errorWidget,
    bool embedded = false,
  }) {
    return StacService.fromNetwork(
      context: context,
      request: request,
      loadingWidget: loadingWidget,
      errorWidget: errorWidget,
      embedded: embedded,
    );
  }

  /// Executes a Stac action from a JSON definition.
  ///
  /// Use this to programmatically trigger Stac actions (like navigation,
  /// network requests, or custom actions) from JSON definitions.
  ///
  /// Returns the result of the action, which varies by action type.
  ///
  /// ## Example
  ///
  /// ```dart
  /// final actionJson = {
  ///   'actionType': 'navigate',
  ///   'routeName': '/details',
  /// };
  /// await Stac.onCallFromJson(actionJson, context);
  /// ```
  static FutureOr<dynamic> onCallFromJson(
    Map<String, dynamic>? json,
    BuildContext context,
  ) {
    return StacService.onCallFromJson(json, context);
  }
}

/// Internal stateless widget that handles fetching and rendering Stac screens.
class _StacView extends StatelessWidget {
  const _StacView({
    required this.routeName,
    this.loadingWidget,
    this.errorWidget,
    required this.embedded,
  });

  final String routeName;
  final Widget? loadingWidget;
  final Widget? errorWidget;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final loadingWidget = this.loadingWidget;
    final errorWidget = this.errorWidget;
    return StacLoadView(
      loadKey: routeName,
      type: 'screen',
      source: routeName,
      load: () async {
        final response = await StacCloud.fetchScreen(routeName: routeName);
        final data = response?.data;
        final stacJson = data is Map ? data['stacJson'] : null;
        if (stacJson == null) {
          throw const FormatException(
            "Expected a screen from Stac Cloud, but the response has no "
            '"stacJson"',
          );
        }
        return decodeStacJsonObject(stacJson);
      },
      loadingWidget: loadingWidget == null ? null : (_) => loadingWidget,
      errorWidget: errorWidget == null ? null : (_, _, _) => errorWidget,
      embedded: embedded,
      opaque: !embedded,
    );
  }
}
