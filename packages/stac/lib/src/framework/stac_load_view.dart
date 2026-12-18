import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stac/src/framework/stac.dart';
import 'package:stac/src/framework/stac_load_defaults.dart';
import 'package:stac/src/framework/stac_load_error.dart';
import 'package:stac/src/framework/stac_service.dart';
import 'package:stac/src/utils/keyed_future_builder.dart';
import 'package:stac_logger/stac_logger.dart';

/// Loads Stac JSON, such as a screen, and shows its loading UI, its error UI
/// or the widget the JSON describes.
///
/// It loads when first built, and again when [loadKey] changes or the error
/// UI calls its `retry` callback. A failed load is reported once, with
/// [StacService.reportLoadError].
///
/// The loading UI is [loadingWidget], or else the app's `loadingBuilder`
/// from [Stac.initialize], or else [StacDefaultLoading]. The error UI is
/// [errorWidget], or else the app's `errorBuilder`, or else
/// [StacLoadErrorCard] in debug builds and [StacLoadRetryButton] in release
/// builds. An [embedded] view skips the app's builders, and in release builds
/// it shows nothing when it fails.
class StacLoadView extends StatefulWidget {
  /// Creates a view that loads with [load].
  const StacLoadView({
    super.key,
    required this.loadKey,
    required this.type,
    required this.source,
    required this.load,
    this.loadingWidget,
    this.errorWidget,
    this.embedded = false,
    this.opaque = false,
    this.beforeRetry,
  });

  /// What's loaded, such as a route name. A rebuild loads again only when
  /// this changes, compared with `==`.
  final Object? loadKey;

  /// What kind of thing loads, as in [StacLoadError.type].
  final String type;

  /// What loads, as in [StacLoadError.source].
  final String source;

  /// Loads the JSON. Decode it with [decodeStacJsonObject].
  final Future<Map<String, dynamic>> Function() load;

  /// This load's own loading UI.
  final LoadingWidgetBuilder? loadingWidget;

  /// This load's own error UI.
  final StacLoadErrorBuilder? errorWidget;

  /// Whether this is part of a native screen rather than a whole screen.
  final bool embedded;

  /// Whether Stac's own loading and error UI fill the space with the theme's
  /// background, as for a whole screen.
  final bool opaque;

  /// Runs before a retry, such as to forget a failed asset.
  final VoidCallback? beforeRetry;

  @override
  State<StacLoadView> createState() => _StacLoadViewState();
}

class _StacLoadViewState extends State<StacLoadView> {
  // Counts retries, so each one loads again.
  int _attempt = 0;

  void _retry() {
    if (!mounted) return;
    widget.beforeRetry?.call();
    setState(() => _attempt++);
  }

  Future<Map<String, dynamic>> _load() async {
    // Read now: by the time the load fails, the widget can describe
    // another load.
    final StacLoadView(:load, :type, :source) = widget;
    try {
      return await load();
    } catch (error, stackTrace) {
      final loadError = StacLoadError.from(
        error,
        stackTrace,
        type: type,
        source: source,
      );
      StacService.reportLoadError(loadError);
      Error.throwWithStackTrace(loadError, stackTrace);
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyedFutureBuilder<Map<String, dynamic>>(
      futureKey: (widget.loadKey, _attempt),
      createFuture: _load,
      builder: (context, snapshot) {
        // A retry keeps the last error in its snapshot while it loads, so
        // check for loading first.
        if (snapshot.connectionState != ConnectionState.done) {
          return _debugCheckLayout(_buildLoading(context));
        }
        final error = snapshot.error;
        if (error != null) {
          final loadError = error is StacLoadError
              ? error
              : StacLoadError.from(
                  error,
                  snapshot.stackTrace,
                  type: widget.type,
                  source: widget.source,
                );
          return _debugCheckLayout(_buildError(context, loadError));
        }
        return StacService.fromJson(snapshot.data, context) ?? const SizedBox();
      },
    );
  }

  Widget _buildLoading(BuildContext context) {
    final own = widget.loadingWidget;
    if (own != null) return own(context);
    final appWide = widget.embedded ? null : StacService.loadingBuilder;
    if (appWide != null) return appWide(context);
    return StacDefaultLoading(opaque: widget.opaque);
  }

  Widget _buildError(BuildContext context, StacLoadError error) {
    final own = widget.errorWidget;
    if (own != null) return own(context, error, _retry);
    final appWide = widget.embedded ? null : StacService.errorBuilder;
    if (appWide != null) return appWide(context, error, _retry);
    if (kDebugMode && StacService.showErrorWidgets) {
      return StacLoadErrorCard(
        error: error,
        onRetry: _retry,
        opaque: widget.opaque,
        embedded: widget.embedded,
      );
    }
    if (widget.embedded) return const SizedBox.shrink();
    return StacLoadRetryButton(onRetry: _retry, opaque: widget.opaque);
  }

  // In debug builds, wraps a screen's loading and error UI in a check that
  // hints at `embedded: true` when the screen is laid out like part of a
  // native screen.
  Widget _debugCheckLayout(Widget child) {
    if (!kDebugMode || widget.embedded) return child;
    return _DebugLayoutCheck(
      description: switch (widget.type) {
        'network' => widget.source,
        final type => '$type "${widget.source}"',
      },
      child: child,
    );
  }
}

/// Logs a hint, once per [description], when its child is laid out with no
/// fixed height or width, as in a `Column`, `Row` or list.
///
/// It's a render object rather than a [LayoutBuilder], so parents that ask
/// for intrinsic sizes, such as an `AlertDialog`'s content, keep working.
class _DebugLayoutCheck extends SingleChildRenderObjectWidget {
  const _DebugLayoutCheck({required this.description, required super.child});

  final String description;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderDebugLayoutCheck(description);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderDebugLayoutCheck renderObject,
  ) {
    renderObject.description = description;
  }
}

class _RenderDebugLayoutCheck extends RenderProxyBox {
  _RenderDebugLayoutCheck(this.description);

  String description;

  // What's been hinted at already, so each hint is logged once.
  static final Set<String> _hinted = {};

  @override
  void performLayout() {
    final unbounded = !constraints.hasBoundedHeight
        ? 'height'
        : !constraints.hasBoundedWidth
        ? 'width'
        : null;
    if (unbounded != null && _hinted.add(description)) {
      Log.w(
        '[Stac] $description is laid out with no fixed $unbounded, as in a '
        'Column, Row or list, so it looks like part of a native screen. If '
        'it is, such as a banner, pass `embedded: true` to it. An embedded '
        "widget doesn't use the app-wide loadingBuilder and errorBuilder, "
        'and in release builds it shows nothing if it fails to load.',
      );
    }
    super.performLayout();
  }
}

/// Decodes [payload] into a JSON object: a map, or text that holds one.
///
/// Throws a [FormatException] for anything else, which
/// [StacLoadError.from] describes as [StacLoadErrorReason.invalidJson].
Map<String, dynamic> decodeStacJsonObject(Object? payload) {
  Object? value = payload;
  if (payload is String) {
    try {
      value = jsonDecode(payload);
    } on FormatException catch (e) {
      // On the web, the exception leaves out the text it couldn't decode,
      // which shows what came back instead of JSON.
      throw FormatException(e.message, payload, e.offset);
    }
  }
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  throw FormatException(switch (value) {
    null => 'Expected a JSON object, got an empty response',
    List() => 'Expected a JSON object, got a JSON list',
    _ => 'Expected a JSON object, got a ${value.runtimeType}',
  });
}
