import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stac/src/framework/stac_load_error.dart';
import 'package:stac/src/framework/stac_service.dart';

/// The spinner Stac shows while a screen, theme or other Stac JSON loads,
/// when neither the app nor the JSON gives a loading widget.
///
/// An [opaque] spinner sits on the theme's background, to fill a whole
/// screen. Otherwise it's centered in the space it gets, and in a `Column` or
/// a list it's only as tall as the spinner.
class StacDefaultLoading extends StatelessWidget {
  /// Creates the default spinner.
  const StacDefaultLoading({super.key, this.opaque = false});

  /// Whether to fill the space with the theme's background.
  final bool opaque;

  @override
  Widget build(BuildContext context) {
    const spinner = Center(child: CircularProgressIndicator());
    return opaque ? const Material(child: spinner) : spinner;
  }
}

/// Release builds' default for a screen that failed to load: a refresh
/// button with no text, so it suits an app in any language.
///
/// Its label is the app's Material translation of "Refresh".
class StacLoadRetryButton extends StatelessWidget {
  /// Creates a refresh button that calls [onRetry].
  const StacLoadRetryButton({
    super.key,
    required this.onRetry,
    this.opaque = false,
  });

  /// Loads the screen again.
  final VoidCallback onRetry;

  /// Whether to fill the space with the theme's background.
  final bool opaque;

  @override
  Widget build(BuildContext context) {
    final label =
        Localizations.of<MaterialLocalizations>(
          context,
          MaterialLocalizations,
        )?.refreshIndicatorSemanticLabel ??
        'Refresh';
    // A tooltip needs an Overlay, which every app's Navigator has. Without
    // one, the icon carries the label instead.
    final hasOverlay = Overlay.maybeOf(context) != null;
    return Material(
      type: opaque ? MaterialType.canvas : MaterialType.transparency,
      child: Center(
        child: IconButton.filledTonal(
          onPressed: onRetry,
          tooltip: hasOverlay ? label : null,
          icon: Icon(Icons.refresh, semanticLabel: hasOverlay ? null : label),
        ),
      ),
    );
  }
}

/// Debug builds' default for a load that failed: why it failed, what to
/// check, and a button that loads it again.
///
/// It's only as big as it needs to be, at most 480 pixels wide, and scrolls
/// when it has less room, so it fits a screen, a dialog or a banner's place.
class StacLoadErrorCard extends StatefulWidget {
  /// Creates a card that describes [error].
  const StacLoadErrorCard({
    super.key,
    required this.error,
    required this.onRetry,
    this.opaque = false,
    this.embedded = false,
  });

  /// The failed load.
  final StacLoadError error;

  /// Loads it again.
  final VoidCallback onRetry;

  /// Whether to fill the space with the theme's background.
  final bool opaque;

  /// Whether the load is part of a native screen, which shows nothing in
  /// release builds.
  final bool embedded;

  @override
  State<StacLoadErrorCard> createState() => _StacLoadErrorCardState();
}

class _StacLoadErrorCardState extends State<StacLoadErrorCard> {
  bool _showError = false;

  // The colors of StacErrorWidget, Stac's card for widgets that fail to
  // parse, so both read the same in any app theme.
  static const _red = Color(0xFFD32F2F);
  static const _redLight = Color(0xFFEF5350);
  static const _background = Color(0xFFFFEBEE);
  static const _tipYellow = Color(0xFFF57F17);
  static const _tipYellowLight = Color(0xFFFBC02D);
  static const _tipBackground = Color(0xFFFFF9C4);
  static const _textDark = Color(0xFF424242);
  static const _textBrown = Color(0xFF795548);
  static const _textGray = Color(0xFF757575);
  static const _codeBackground = Color(0xFFF5F5F5);

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    final message = error.message;
    final details = stacLoadErrorDetails(error);
    final hints = stacLoadErrorHints(error);

    final card = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _background,
        border: Border.all(color: _redLight, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error, color: _red, size: 24),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  stacLoadErrorTitle(error),
                  style: const TextStyle(
                    color: _red,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            stacLoadErrorReasonLabel(error.reason),
            style: const TextStyle(
              color: _textDark,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 4),
            SelectableText(
              message,
              style: const TextStyle(color: _textDark, fontSize: 13),
            ),
          ],
          if (details.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final (label, value) in details) _detail(label, value),
          ],
          if (hints.isNotEmpty) ...[
            const SizedBox(height: 12),
            _whatToCheck(hints),
          ],
          if (_showError) ...[
            const SizedBox(height: 12),
            _code('${error.error}'),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: widget.onRetry,
                style: FilledButton.styleFrom(backgroundColor: _red),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
              ),
              TextButton(
                onPressed: () => setState(() => _showError = !_showError),
                style: TextButton.styleFrom(foregroundColor: _red),
                child: Text(_showError ? 'Hide error' : 'Show error'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            widget.embedded
                ? 'Debug builds only. Release builds show nothing here.'
                : 'Debug builds only. Release builds show a refresh button.',
            style: const TextStyle(color: _textGray, fontSize: 11),
          ),
        ],
      ),
    );

    Widget content = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: card,
        ),
      ),
    );
    if (widget.opaque) content = SafeArea(child: content);
    return Material(
      type: widget.opaque ? MaterialType.canvas : MaterialType.transparency,
      child: content,
    );
  }

  Widget _detail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: SelectableText.rich(
        TextSpan(
          style: const TextStyle(color: _textDark, fontSize: 12),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _whatToCheck(List<String> hints) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _tipBackground,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _tipYellowLight),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'What to check',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: _tipYellow,
            ),
          ),
          const SizedBox(height: 4),
          for (final hint in hints)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '• $hint',
                style: const TextStyle(fontSize: 12, color: _textBrown),
              ),
            ),
        ],
      ),
    );
  }

  Widget _code(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _codeBackground,
        borderRadius: BorderRadius.circular(4),
      ),
      child: SelectableText(
        text,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          color: _textDark,
        ),
      ),
    );
  }
}

/// The card's title, such as `Couldn't load screen "home"`.
String stacLoadErrorTitle(StacLoadError error) => switch (error.type) {
  'screen' ||
  'theme' ||
  'asset' => "Couldn't load ${error.type} \"${error.source}\"",
  'network' => "Couldn't load ${error.source}",
  final type => "Couldn't load ${type ?? 'Stac JSON'} from ${error.source}",
};

/// A few words for [reason], such as `Not found`.
String stacLoadErrorReasonLabel(StacLoadErrorReason reason) => switch (reason) {
  StacLoadErrorReason.notFound => 'Not found',
  StacLoadErrorReason.offline => 'No response',
  StacLoadErrorReason.overLimit => 'Over the usage limit',
  StacLoadErrorReason.invalidJson => 'Not Stac JSON',
  StacLoadErrorReason.other => 'Failed',
};

/// Whether [error] is a screen or theme from Stac Cloud, rather than from a
/// URL of the app's own.
bool _fromStacCloud(StacLoadError error) =>
    error.type == 'screen' ||
    (error.type == 'theme' &&
        !(Uri.tryParse(error.source)?.hasScheme ?? false));

/// Labeled details of [error], such as its status code and URL.
List<(String, String)> stacLoadErrorDetails(StacLoadError error) {
  final url = error.url;
  return [
    if (error.statusCode != null) ('Status', '${error.statusCode}'),
    if (_fromStacCloud(error))
      ('Project ID', StacService.options?.projectId ?? 'not set'),
    if (url != null) ('URL', '$url'),
  ];
}

/// What to check for [error], one sentence each.
List<String> stacLoadErrorHints(StacLoadError error) {
  final host = error.url?.host;
  switch (error.reason) {
    case StacLoadErrorReason.notFound:
      if (error.type == 'asset') {
        return [
          'Check the path, and that pubspec.yaml lists the file under '
              '`flutter: assets:`.',
          'A new asset needs a full restart, not a hot reload.',
        ];
      }
      if (_fromStacCloud(error)) {
        return [
          'Check the ${error.type} name. Names are case-sensitive.',
          'Check that it was deployed with `stac deploy`.',
          'Check that the project ID is the one it was deployed to. With a '
              'wrong project ID, Stac Cloud also answers "not found".',
        ];
      }
      return ['Check the URL.'];
    case StacLoadErrorReason.offline:
      return [
        'Check the connection, and that ${host ?? 'the server'} is up.',
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS)
          'macOS apps need the com.apple.security.network.client entitlement '
              'in macos/Runner/DebugProfile.entitlements and '
              'Release.entitlements.',
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          'Android release builds also need the INTERNET permission in '
              'android/app/src/main/AndroidManifest.xml.',
        if (kIsWeb)
          'On the web, a request that the server\'s CORS rules block fails '
              'the same way.',
      ];
    case StacLoadErrorReason.overLimit:
      return [
        "See the project's usage in the Stac Console at "
            'https://console.stac.dev.',
      ];
    case StacLoadErrorReason.invalidJson:
      if (error.type == 'asset') {
        return ['Check that the file holds a JSON object with a "type".'];
      }
      return [
        if (!_fromStacCloud(error))
          'Check that ${error.url ?? error.source} returns Stac JSON: a JSON '
              'object with a "type".',
        'A Wi-Fi login page or a proxy can answer with an HTML page instead.',
      ];
    case StacLoadErrorReason.other:
      final statusCode = error.statusCode;
      if (statusCode != null && statusCode >= 500) {
        return ['The server had a problem. Retry, or check its logs.'];
      }
      if (statusCode == 400 && _fromStacCloud(error)) {
        return [
          'Check the ${error.type} name, and the project ID in the options '
              'passed to Stac.initialize.',
        ];
      }
      return const [];
  }
}

/// [error] as one log entry: what failed and why, its details, and what to
/// check.
String describeStacLoadError(StacLoadError error) {
  final buffer = StringBuffer('[Stac] ${stacLoadErrorTitle(error)}: ')
    ..write(stacLoadErrorReasonLabel(error.reason).toLowerCase());
  final message = error.message;
  if (message != null) buffer.write('. $message');
  for (final (label, value) in stacLoadErrorDetails(error)) {
    buffer.write('\n$label: $value');
  }
  for (final hint in stacLoadErrorHints(error)) {
    buffer.write('\n- $hint');
  }
  return buffer.toString();
}
