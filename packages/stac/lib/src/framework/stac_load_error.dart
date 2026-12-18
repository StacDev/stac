import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:stac/src/framework/stac_error.dart';

/// Why Stac couldn't load a screen, a theme or other Stac JSON.
enum StacLoadErrorReason {
  /// It isn't there.
  ///
  /// A screen or theme name that wasn't deployed with `stac deploy`, or a
  /// project ID that isn't the project it was deployed to; a URL that
  /// answered 404; or an asset that isn't listed in `pubspec.yaml`.
  notFound,

  /// No response came back.
  ///
  /// The device is offline, the server is down or unreachable, or the
  /// request timed out. A macOS app without the
  /// `com.apple.security.network.client` entitlement can't make requests,
  /// and on the web a request that the server's CORS rules block fails the
  /// same way.
  offline,

  /// The Stac Cloud project has used its limit of UI loads.
  ///
  /// [StacLoadError.message] has the server's explanation. The project's
  /// usage is in the Stac Console.
  overLimit,

  /// The response wasn't Stac JSON, such as an HTML page from a Wi-Fi login
  /// page or a proxy.
  invalidJson,

  /// Anything else, such as a server error. [StacLoadError.message] and
  /// [StacError.error] say more.
  other,
}

/// A screen, theme or other Stac JSON that failed to load, and why.
///
/// The `errorBuilder` passed to `Stac.initialize` gets one to build the
/// error UI, and its `onError` gets one to report the failure.
///
/// ```dart
/// errorBuilder: (context, error, retry) {
///   final text = switch (error.reason) {
///     StacLoadErrorReason.offline => 'You are offline.',
///     _ => 'Something went wrong.',
///   };
///   return Center(
///     child: Column(
///       mainAxisSize: MainAxisSize.min,
///       children: [
///         Text(text),
///         TextButton(onPressed: retry, child: const Text('Try again')),
///       ],
///     ),
///   );
/// },
/// ```
class StacLoadError extends StacError {
  /// Creates a [StacLoadError]. To describe any error a load threw, use
  /// [StacLoadError.from].
  const StacLoadError({
    required this.reason,
    required String super.type,
    required this.source,
    required super.error,
    this.message,
    this.statusCode,
    this.url,
    super.stackTrace,
  });

  /// Describes [error], thrown while loading [source], as a [StacLoadError].
  ///
  /// [type] says what was loading: `'screen'`, `'theme'`, `'network'`,
  /// `'asset'`, or the type of the widget that loads, such as
  /// `'dynamicView'`. An [error] that's already a [StacLoadError] is returned
  /// as it is.
  factory StacLoadError.from(
    Object error,
    StackTrace? stackTrace, {
    required String type,
    required String source,
  }) {
    if (error is StacLoadError) return error;
    StacLoadError create(
      StacLoadErrorReason reason,
      String? message, {
      int? statusCode,
      Uri? url,
    }) => StacLoadError(
      reason: reason,
      type: type,
      source: source,
      error: error,
      message: message,
      statusCode: statusCode,
      url: url,
      stackTrace: stackTrace,
    );

    if (error is DioException) {
      final url = error.requestOptions.uri;
      switch (error.type) {
        case DioExceptionType.connectionError:
          return create(
            StacLoadErrorReason.offline,
            'No response from ${_host(url)}',
            url: url,
          );
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return create(
            StacLoadErrorReason.offline,
            'No response from ${_host(url)} in time',
            url: url,
          );
        case DioExceptionType.badResponse:
          final statusCode = error.response?.statusCode;
          final body = error.response?.data;
          final bodyError = _field(body, 'error');
          final bodyMessage = _field(body, 'message');
          if (statusCode == 404) {
            return create(
              StacLoadErrorReason.notFound,
              bodyError ?? 'Not found',
              statusCode: statusCode,
              url: url,
            );
          }
          if (statusCode == 403 && bodyError == 'Usage limit exceeded') {
            return create(
              StacLoadErrorReason.overLimit,
              bodyMessage ?? bodyError,
              statusCode: statusCode,
              url: url,
            );
          }
          return create(
            StacLoadErrorReason.other,
            bodyError ?? bodyMessage ?? 'The server answered $statusCode',
            statusCode: statusCode,
            url: url,
          );
        case DioExceptionType.badCertificate:
          return create(
            StacLoadErrorReason.other,
            "${_host(url)}'s certificate isn't trusted",
            url: url,
          );
        case DioExceptionType.cancel:
          return create(
            StacLoadErrorReason.other,
            'The request was cancelled',
            url: url,
          );
        default:
          // Such as an unknown error, or a response that took too long to
          // decode.
          return create(
            StacLoadErrorReason.other,
            '${error.error ?? error.message ?? error}',
            url: url,
          );
      }
    }
    if (error is FormatException) {
      final received = error.source;
      return create(
        StacLoadErrorReason.invalidJson,
        received is! String
            ? error.message
            : received.trim().isEmpty
            ? 'Expected JSON, got an empty response'
            : 'Expected JSON, got: ${_snippet(received)}',
      );
    }
    if (error is FlutterError &&
        error.message.contains('Unable to load asset')) {
      return create(StacLoadErrorReason.notFound, 'No asset at $source');
    }
    // A plain Exception's text starts with "Exception: ", which adds nothing.
    final text = '$error';
    return create(
      StacLoadErrorReason.other,
      error is Exception && text.startsWith('Exception: ')
          ? text.substring('Exception: '.length)
          : text,
    );
  }

  /// Why the load failed.
  final StacLoadErrorReason reason;

  /// What was loading: a screen or theme name, a URL, or an asset path.
  final String source;

  /// A short explanation, such as the server's message
  /// `Screen 'home' not found`.
  final String? message;

  /// The HTTP status code, when the server answered.
  final int? statusCode;

  /// The URL that was requested, when there was a request.
  final Uri? url;

  @override
  String toString() {
    final status = statusCode == null ? '' : ', HTTP $statusCode';
    // Worded like the debug screen's title, such as `couldn't load screen
    // "home"` or `couldn't load "https://..."`.
    final what = switch (type) {
      'network' => '"$source"',
      'dynamicView' => 'dynamicView from "$source"',
      _ => '$type "$source"',
    };
    return 'StacLoadError(${reason.name}$status): '
        "couldn't load $what${message == null ? '' : ': $message'}";
  }

  static String _host(Uri url) => url.host.isEmpty ? '$url' : url.host;

  // A field of an error response's JSON body, such as Stac Cloud's
  // `{"error": "Screen 'home' not found"}`.
  static String? _field(Object? body, String name) {
    if (body is String) {
      try {
        body = jsonDecode(body);
      } on FormatException {
        return null;
      }
    }
    if (body is Map) {
      final value = body[name];
      if (value is String && value.isNotEmpty) return value;
    }
    return null;
  }

  // The start of [text] on one line, to show what came back.
  static String _snippet(String text) {
    final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return line.length <= 80 ? line : '${line.substring(0, 80)}…';
  }
}
