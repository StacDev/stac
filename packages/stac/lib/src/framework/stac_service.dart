import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoLocalizations;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide ErrorWidgetBuilder;
import 'package:flutter/services.dart';
import 'package:stac/src/framework/stac.dart';
import 'package:stac/src/framework/stac_error.dart';
import 'package:stac/src/framework/stac_load_defaults.dart';
import 'package:stac/src/framework/stac_load_error.dart';
import 'package:stac/src/framework/stac_load_view.dart';
import 'package:stac/src/framework/stac_registry.dart';
import 'package:stac/src/models/stac_cache_config.dart';
import 'package:stac/src/models/stac_state_config.dart';
import 'package:stac/src/services/stac_state_service.dart';
import 'package:stac/src/parsers/actions/stac_form_validate/stac_form_validate_parser.dart';
import 'package:stac/src/parsers/actions/stac_get_form_value/stac_get_form_value_parser.dart';
import 'package:stac/src/parsers/actions/stac_network_request/stac_network_request_parser.dart';
import 'package:stac/src/parsers/parsers.dart';
import 'package:stac/src/parsers/widgets/stac_app_bar/stac_app_bar_parser.dart';
import 'package:stac/src/parsers/widgets/stac_inkwell/stac_inkwell_parser.dart';
import 'package:stac/src/parsers/widgets/stac_row/stac_row_parser.dart';
import 'package:stac/src/parsers/widgets/stac_text/stac_text_parser.dart';
import 'package:stac/src/parsers/widgets/stac_tool_tip/stac_tool_tip_parser.dart';
import 'package:stac/src/services/stac_network_service.dart';
import 'package:stac/src/utils/variable_resolver.dart';
import 'package:stac_core/stac_core.dart';
import 'package:stac_framework/stac_framework.dart';
import 'package:stac_logger/stac_logger.dart';

/// Internal service that manages Stac parsers, actions, and rendering.
///
/// This service is the core of the Stac framework, responsible for:
/// - Registering and managing widget and action parsers
/// - Converting JSON to Flutter widgets
/// - Handling errors with proper error widgets
/// - Loading widgets from network and assets
///
/// Initialize with [initialize] before using any Stac widgets:
/// ```dart
/// await StacService.initialize(
///   parsers: [...],
///   actionParsers: [...],
///   showErrorWidgets: true,
/// );
/// ```
class StacService {
  // Error message constants
  static const String _errorWidgetTypeNotSupported =
      'Widget type not found or not supported';
  static const String _errorActionTypeNotSupported =
      'Action type not found or not supported';

  static final _parsers = <StacParser>[
    const StacContainerParser(),
    const StacTextParser(),
    const StacTextFieldParser(),
    const StacElevatedButtonParser(),
    const StacImageParser(),
    const StacIconParser(),
    const StacCenterParser(),
    const StacRowParser(),
    const StacColumnParser(),
    const StacCustomScrollViewParser(),
    const StacStackParser(),
    const StacPositionedParser(),
    const StacIconButtonParser(),
    const StacFloatingActionButtonParser(),
    const StacOutlinedButtonParser(),
    const StacPaddingParser(),
    const StacAppBarParser(),
    const StacTextButtonParser(),
    const StacScaffoldParser(),
    const StacSizedBoxParser(),
    const StacFractionallySizedBoxParser(),
    const StacTextFormFieldParser(),
    const StacTabBarViewParser(),
    const StacTabBarParser(),
    const StacListTileParser(),
    const StacCardParser(),
    const StacBottomNavigationBarParser(),
    const StacNavigationBarParser(),
    const StacListViewParser(),
    const StacDefaultTabControllerParser(),
    const StacSingleChildScrollViewParser(),
    const StacAlertDialogParser(),
    const StacTabParser(),
    const StacFormParser(),
    const StacCheckBoxParser(),
    const StacExpandedParser(),
    const StacFlexibleParser(),
    const StacSpacerParser(),
    const StacSafeAreaParser(),
    const StacSwitchParser(),
    const StacAlignParser(),
    const StacPageViewParser(),
    const StacRefreshIndicatorParser(),
    const StacNetworkWidgetParser(),
    const StacCircleAvatarParser(),
    const StacChipParser(),
    const StacGridViewParser(),
    const StacFilledButtonParser(),
    const StacBottomNavigationViewParser(),
    const StacNavigationViewParser(),
    const StacDefaultBottomNavigationControllerParser(),
    const StacDefaultNavigationControllerParser(),
    const StacWrapParser(),
    const StacAutoCompleteParser(),
    const StacBadgeParser(),
    const StacToolTipParser(),
    const StacTableParser(),
    const StacTableCellParser(),
    const StacCarouselViewParser(),
    const StacColoredBoxParser(),
    const StacDividerParser(),
    const StacDrawerParser(),
    const StacCircularProgressIndicatorParser(),
    const StacLinearProgressIndicatorParser(),
    const StacHeroParser(),
    const StacRadioParser(),
    const StacRadioGroupParser(),
    const StacSliderParser(),
    const StacSliverAppBarParser(),
    const StacSliverGridParser(),
    const StacSliverFillRemainingParser(),
    const StacSliverListParser(),
    const StacSliverVisibilityParser(),
    const StacSliverOpacityParser(),
    const StacSliverSafeAreaParser(),
    const StacSliverPaddingParser(),
    const StacSliverToBoxAdapterParser(),
    const StacOpacityParser(),
    const StacPlaceholderParser(),
    const StacAspectRatioParser(),
    const StacFittedBoxParser(),
    const StacLimitedBoxParser(),
    const StacIntrinsicHeightParser(),
    const StacIntrinsicWidthParser(),
    const StacDynamicViewParser(),
    const StacDropdownMenuParser(),
    const StacClipRRectParser(),
    const StacClipOvalParser(),
    const StacGestureDetectorParser(),
    const StacSetValueParser(),
    const StacInkwellParser(),
    const StacConditionalParser(),
    const StacObserverParser(),
    const StacLifecycleParser(),
    const StacVisibilityParser(),
    const StacBackdropFilterParser(),
    const StacVerticalDividerParser(),
    const StacSelectableTextParser(),
  ];

  static final _actionParsers = <StacActionParser>[
    const StacNoneActionParser(),
    const StacNavigateActionParser(),
    const StacNetworkRequestParser(),
    const StacModalBottomSheetActionParser(),
    const StacDialogActionParser(),
    const StacGetFormValueParser(),
    const StacFormValidateParser(),
    const StacSnackBarParser(),
    const StacSetValueActionParser(),
    const StacUpdateListActionParser(),
    const StacMultiActionParser(),
    const StacDelayActionParser(),
  ];

  static StacOptions? _options;
  static StacOptions? get options => _options;

  static bool _showErrorWidgets = true;
  static bool _logStackTraces = true;

  // Optional global parse-error widget builder supplied by the app.
  static StacErrorWidgetBuilder? _errorWidgetBuilder;

  // The app's loading and error UI for screens, and its error callback.
  static LoadingWidgetBuilder? _loadingBuilder;
  static StacLoadErrorBuilder? _errorBuilder;
  static StacErrorCallback? _onError;

  /// The loading UI for screens, from [Stac.initialize]'s `loadingBuilder`.
  static LoadingWidgetBuilder? get loadingBuilder => _loadingBuilder;

  /// The error UI for screens, from [Stac.initialize]'s `errorBuilder`.
  static StacLoadErrorBuilder? get errorBuilder => _errorBuilder;

  /// Whether debug builds show Stac's error widgets, from
  /// [Stac.initialize]'s `showErrorWidgets`.
  static bool get showErrorWidgets => _showErrorWidgets;

  // Default cache configuration for all Stac widgets and StacCloud calls.
  static StacCacheConfig _defaultCacheConfig = const StacCacheConfig(
    strategy: StacCacheStrategy.networkFirst,
  );
  static StacCacheConfig get defaultCacheConfig => _defaultCacheConfig;

  // State of the debug check for an app from material_ui or cupertino_ui: the
  // contexts it has checked, the contexts above an app that it checks after
  // the frame, and whether it has warned.
  static final Expando<bool> _debugCheckedContexts = Expando<bool>();
  static final List<BuildContext> _debugContextsAboveApp = [];
  static bool _debugWarnedAboutApp = false;

  // Stac's widgets come from package:material_ui and package:cupertino_ui, so
  // they only get the theme and localizations of an app from those packages.
  // Under any other app, such as a MaterialApp from
  // package:flutter/material.dart, they ignore the app's theme, and widgets
  // such as app bars and text fields throw. Warns once, in debug builds.
  //
  // Each context is checked once, against its nearest Localizations. A
  // context above the app, as in `MaterialApp(home: Stac.fromJson(json,
  // context))`, has none, and a static screen parsed with it never parses
  // again under the app. So the first Localizations below that context is
  // checked once the frame is built. It reads Localizations without depending
  // on them, so it's safe to run from initState too.
  static void _debugCheckApp(BuildContext context) {
    assert(() {
      if (_debugWarnedAboutApp || _debugCheckedContexts[context] != null) {
        return true;
      }
      _debugCheckedContexts[context] = true;
      final localizations = context
          .findAncestorWidgetOfExactType<Localizations>();
      if (localizations != null) {
        _debugCheckLocalizations(localizations);
      } else {
        if (_debugContextsAboveApp.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _debugCheckBelowContexts(),
          );
        }
        _debugContextsAboveApp.add(context);
      }
      return true;
    }());
  }

  static void _debugCheckBelowContexts() {
    final contexts = List.of(_debugContextsAboveApp);
    _debugContextsAboveApp.clear();
    for (final context in contexts) {
      if (_debugWarnedAboutApp) return;
      if (!context.mounted) continue;
      Localizations? below;
      void visit(Element element) {
        if (below != null) return;
        final widget = element.widget;
        if (widget is Localizations) {
          below = widget;
        } else {
          element.visitChildren(visit);
        }
      }

      context.visitChildElements(visit);
      final localizations = below;
      if (localizations != null) _debugCheckLocalizations(localizations);
    }
  }

  // A MaterialApp from material_ui provides material_ui's
  // MaterialLocalizations, which MaterialUiCompatibilityBridge keeps, and a
  // CupertinoApp from cupertino_ui provides cupertino_ui's
  // CupertinoLocalizations.
  static void _debugCheckLocalizations(Localizations localizations) {
    final types = localizations.delegates.map((delegate) => delegate.type);
    if (types.contains(MaterialLocalizations) ||
        types.contains(CupertinoLocalizations)) {
      return;
    }
    _debugWarnedAboutApp = true;
    Log.w(
      'Stac builds its widgets with package:material_ui and '
      "package:cupertino_ui, but the app above this widget isn't a "
      'MaterialApp or CupertinoApp from those packages, so they ignore your '
      'app theme, and widgets such as app bars and text fields throw. If your '
      'app imports package:flutter/material.dart or '
      'package:flutter/cupertino.dart, migrate it with '
      '`dart fix --apply --code=migrate_design_widgets`. '
      'See https://docs.flutter.dev/release/breaking-changes/material-ui-and-cupertino-ui',
    );
  }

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
    _options = options;
    if (cacheConfig != null) {
      _defaultCacheConfig = cacheConfig;
    }
    _parsers.addAll(parsers);
    _actionParsers.addAll(actionParsers);
    StacRegistry.instance.registerAll(_parsers, override);
    StacRegistry.instance.registerAllActions(_actionParsers, override);
    StacNetworkService.initialize(dio ?? Dio());
    _showErrorWidgets = showErrorWidgets;
    _logStackTraces = logStackTraces;
    _errorWidgetBuilder = errorWidgetBuilder;
    _loadingBuilder = loadingBuilder;
    _errorBuilder = errorBuilder;
    _onError = onError;
    await _loadState(state ?? const StacStateConfig());
  }

  // Restores the values saved on the device and fills the rest from
  // `initial`, so screens can read them from the start. That includes keys a
  // screen saved with `persist: true`, which keep being saved.
  static Future<void> _loadState(StacStateConfig state) async {
    // Reading the device needs Flutter's binding, which `runApp` would only
    // set up later.
    WidgetsFlutterBinding.ensureInitialized();
    final registry = StacRegistry.instance;
    final stored = await StacStateService.readAll();
    registry.persistKeys({...state.persisted, ...stored.keys});
    registry.load({...state.initial, ...stored});
    registry.defineDerived(state.derived);
  }

  static Widget? fromJson(Map<String, dynamic>? json, BuildContext context) {
    _debugCheckApp(context);
    try {
      if (json == null) {
        return null;
      }

      // Safely extract widget type with validation
      final widgetType = json['type'];
      if (widgetType == null) {
        throw FormatException('Missing required "type" field in JSON');
      }

      if (widgetType is! String) {
        throw TypeError();
      }

      final stacParser = StacRegistry.instance.getParser(widgetType);

      if (stacParser == null) {
        Log.w('Widget type [$widgetType] not supported');
        final error = StacError(
          type: widgetType,
          error: Exception(_errorWidgetTypeNotSupported),
          json: json,
        );
        reportError(error);

        // Return error widget if enabled (debug-only)
        if (_showErrorWidgets && kDebugMode) {
          return _buildErrorWidget(context: context, error: error);
        }
        return null;
      }

      // Resolve variables in JSON (skip for setValue to avoid recursion)
      final resolvedJson = widgetType == WidgetType.setValue.name
          ? json
          : resolveVariablesInJson(json, StacRegistry.instance);

      final model = stacParser.getModel(resolvedJson);
      return stacParser.parse(context, model);
    } catch (e, stackTrace) {
      final error = StacError(
        type: json?['type']?.toString(),
        error: e,
        json: json,
        stackTrace: stackTrace,
      );
      // Log error with full context
      _logError(
        category: 'Widget Parse Error',
        type: error.type,
        error: e,
        stackTrace: stackTrace,
      );
      reportError(error);

      // Return error widget if enabled (debug-only)
      if (_showErrorWidgets && kDebugMode) {
        return _buildErrorWidget(context: context, error: error);
      }
    }
    return null;
  }

  static Widget? fromStacWidget({
    required StacWidget widget,
    required BuildContext context,
  }) {
    _debugCheckApp(context);
    try {
      final widgetType = widget.type;
      final stacParser = StacRegistry.instance.getParser(widgetType);

      if (stacParser == null) {
        Log.w('Widget type [$widgetType] not supported');
        final error = StacError(
          type: widgetType,
          error: Exception(_errorWidgetTypeNotSupported),
          json: widget.toJson(),
        );
        reportError(error);

        // Return error widget if enabled (debug-only)
        if (_showErrorWidgets && kDebugMode) {
          return _buildErrorWidget(context: context, error: error);
        }
        return null;
      }

      // Resolve variables in JSON (skip for setValue to avoid recursion)
      final resolvedJson = widgetType == WidgetType.setValue.name
          ? widget.toJson()
          : resolveVariablesInJson(widget.toJson(), StacRegistry.instance);

      final model = stacParser.getModel(resolvedJson);
      return stacParser.parse(context, model);
    } catch (e, stackTrace) {
      final error = StacError(
        type: widget.type,
        error: e,
        json: widget.toJson(),
        stackTrace: stackTrace,
      );
      _logError(
        category: 'Widget Parse Error',
        type: widget.type,
        error: e,
        stackTrace: stackTrace,
      );
      reportError(error);

      // Return error widget if enabled (debug-only)
      if (_showErrorWidgets && kDebugMode) {
        return _buildErrorWidget(context: context, error: error);
      }
    }
    return null;
  }

  static FutureOr<dynamic> onCallFromJson(
    Map<String, dynamic>? json,
    BuildContext context,
  ) {
    try {
      if (json == null) {
        return null;
      }

      // Safely extract action type with validation
      final actionType = json['actionType'];
      if (actionType == null) {
        throw FormatException('Missing required "actionType" field in JSON');
      }

      if (actionType is! String) {
        throw TypeError();
      }

      final stacActionParser = StacRegistry.instance.getActionParser(
        actionType,
      );

      // Placeholders in actions are filled when the action runs, so they
      // see current state and form values.
      json = resolveActionJson(json, context);

      if (stacActionParser == null) {
        Log.w('Action type [$actionType] not supported');

        // Optionally show error widget for actions too (consistency)
        if (_showErrorWidgets && kDebugMode) {
          // Actions don't return widgets, so just log the error
          _logError(
            category: 'Action Parse Error',
            type: actionType,
            error: Exception(_errorActionTypeNotSupported),
          );
        }
        reportError(
          StacError(
            type: actionType,
            error: Exception(_errorActionTypeNotSupported),
            json: json,
          ),
        );
        return null;
      }

      final model = stacActionParser.getModel(json);
      return stacActionParser.onCall(context, model);
    } catch (e, stackTrace) {
      _logError(
        category: 'Action Parse Error',
        type: json?['actionType']?.toString(),
        error: e,
        stackTrace: stackTrace,
      );
      reportError(
        StacError(
          type: json?['actionType']?.toString(),
          error: e,
          json: json,
          stackTrace: stackTrace,
        ),
      );
    }
    return null;
  }

  static Widget fromNetwork({
    required StacNetworkRequest request,
    required BuildContext context,
    LoadingWidgetBuilder? loadingWidget,
    ErrorWidgetBuilder? errorWidget,
    bool embedded = false,
  }) {
    // Filled now, so a request from an action uses the values from when the
    // action ran, though it's sent when its page, dialog or sheet first
    // builds.
    final prepared = StacNetworkService.prepare(context, request);
    return StacLoadView(
      loadKey: prepared.key,
      type: 'network',
      source: prepared.url,
      load: () async => decodeStacJsonObject((await prepared.send())?.data),
      loadingWidget: loadingWidget,
      errorWidget: errorWidget == null
          ? null
          : (context, error, _) => errorWidget(context, error),
      embedded: embedded,
    );
  }

  static Widget fromAssets(
    String assetPath, {
    LoadingWidgetBuilder? loadingWidget,
    ErrorWidgetBuilder? errorWidget,
    bool embedded = false,
  }) {
    return StacLoadView(
      loadKey: assetPath,
      type: 'asset',
      source: assetPath,
      load: () async =>
          decodeStacJsonObject(await rootBundle.loadString(assetPath)),
      // The bundle keeps a failed load, so a retry would fail again.
      beforeRetry: () => rootBundle.evict(assetPath),
      loadingWidget: loadingWidget,
      errorWidget: errorWidget == null
          ? null
          : (context, error, _) => errorWidget(context, error),
      embedded: embedded,
    );
  }

  /// Reports a screen, theme or other Stac JSON that failed to load.
  ///
  /// Debug builds log why it failed and what to check. In every build mode,
  /// [error] goes to the `onError` callback passed to [Stac.initialize].
  /// Stac reports its own loads; call this for a load of your own, such as
  /// in a custom parser.
  static void reportLoadError(StacLoadError error) {
    Log.e(describeStacLoadError(error));
    // Only an unexpected error's stack trace helps: one for a failed request
    // shows Dio's internals.
    final stackTrace = error.stackTrace;
    if (_logStackTraces &&
        stackTrace != null &&
        error.reason == StacLoadErrorReason.other &&
        error.statusCode == null) {
      Log.e('Stack trace:\n${_firstFrames(stackTrace)}');
    }
    reportError(error);
  }

  /// The first [count] frames of [stackTrace], which show where a load
  /// failed. A load that fails before its first `await` also has the whole
  /// widget build below it, hundreds of frames that say nothing more.
  static String _firstFrames(StackTrace stackTrace, {int count = 10}) {
    final lines = stackTrace.toString().trimRight().split('\n');
    if (lines.length <= count) return lines.join('\n');
    return [
      ...lines.take(count),
      '(${lines.length - count} more frames)',
    ].join('\n');
  }

  /// Passes [error] to the `onError` callback passed to [Stac.initialize],
  /// if there is one, in every build mode.
  ///
  /// The callback runs in a microtask, so it never runs while widgets build,
  /// such as for a widget that fails to parse, and it can call `setState`.
  /// If it throws, debug builds log it, and it goes no further.
  static void reportError(StacError error) {
    final onError = _onError;
    if (onError == null) return;
    scheduleMicrotask(() {
      try {
        onError(error);
      } catch (e, stackTrace) {
        _logError(
          category: 'onError Callback Error',
          error: e,
          stackTrace: stackTrace,
        );
      }
    });
  }

  /// Centralized error logging with consistent formatting.
  static void _logError({
    required String category,
    String? type,
    required Object error,
    StackTrace? stackTrace,
  }) {
    // Build compact error message
    final buffer = StringBuffer('[Stac $category]');

    if (type != null) {
      buffer.write(' Type: "$type"');
    }

    buffer.write(' - $error');

    Log.e(buffer.toString());

    // Log stack trace separately if available and enabled
    if (_logStackTraces && stackTrace != null) {
      Log.e('Stack trace:\n$stackTrace');
    }
  }

  /// Builds an error widget with contextual information.
  ///
  /// Uses the custom [StacErrorWidgetBuilder] if provided during initialization,
  /// otherwise falls back to the default [StacErrorWidget].
  ///
  /// Only shown in debug mode when [_showErrorWidgets] is true.
  static Widget _buildErrorWidget({
    required BuildContext context,
    required StacError error,
  }) {
    // Prefer custom builder if provided
    if (_errorWidgetBuilder != null) {
      return _errorWidgetBuilder!(context, error);
    }

    return StacErrorWidget(errorDetails: error);
  }
}
