import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:stac/src/framework/stac_load_error.dart';
import 'package:stac/src/services/stac_cloud.dart';
import 'package:stac/src/services/stac_network_service.dart';
import 'package:stac_core/actions/network_request/stac_network_request.dart';
import 'package:stac_core/foundation/theme/stac_theme/stac_theme.dart';
import 'package:stac_logger/stac_logger.dart';

/// Provides helpers to load [StacTheme] definitions for [StacApp].
///
/// Can be used as a wrapper to fetch themes from different sources:
/// ```dart
/// // From DSL (StacTheme object)
/// StacAppTheme.dsl(theme: myTheme)
///
/// // From cloud
/// StacAppTheme(name: "xyz")
///
/// // From network
/// StacAppTheme.network(context: context, request: request)
///
/// // From JSON
/// StacAppTheme.json(payload: jsonData)
/// ```
class StacAppTheme {
  /// Creates a [StacAppTheme] wrapper for using a DSL theme.
  ///
  /// The [theme] should be a `StacTheme` object defined with `@StacThemeRef` annotation.
  const StacAppTheme.dsl({required StacTheme theme})
    : _source = _ThemeSource.dsl,
      name = null,
      _context = null,
      _request = null,
      _jsonPayload = null,
      _dslTheme = theme;

  /// Creates a [StacAppTheme] wrapper for fetching a theme from the cloud by [name].
  const StacAppTheme({required this.name})
    : _source = _ThemeSource.cloud,
      _context = null,
      _request = null,
      _jsonPayload = null,
      _dslTheme = null;

  /// Creates a [StacAppTheme] wrapper for fetching a theme from network.
  const StacAppTheme.network({
    required BuildContext this._context,
    required StacNetworkRequest this._request,
  }) : _source = _ThemeSource.network,
       name = null,
       _jsonPayload = null,
       _dslTheme = null;

  /// Creates a [StacAppTheme] wrapper for creating a theme from JSON.
  const StacAppTheme.json({required dynamic payload})
    : _source = _ThemeSource.json,
      name = null,
      _context = null,
      _request = null,
      _jsonPayload = payload,
      _dslTheme = null;

  /// The name of the theme to fetch from cloud (only used for cloud source).
  final String? name;

  final _ThemeSource _source;
  final BuildContext? _context;
  final StacNetworkRequest? _request;
  final Object? _jsonPayload;
  final StacTheme? _dslTheme;

  /// Resolves the theme based on the configured source.
  ///
  /// Throws a [StacLoadError] when a cloud or network theme fails to load,
  /// such as a cloud theme that wasn't deployed or a request with no
  /// response. Returns `null` if the payload isn't a theme, such as JSON
  /// that isn't an object.
  Future<StacTheme?> resolve() async {
    switch (_source) {
      case _ThemeSource.dsl:
        return _dslTheme;
      case _ThemeSource.cloud:
        final themeName = name!;
        return _describeFailure(
          themeName,
          () => fromCloud(themeName: themeName),
        );
      case _ThemeSource.network:
        final request = _request!;
        return _describeFailure(
          request.url,
          () => fromNetwork(context: _context!, request: request),
        );
      case _ThemeSource.json:
        return fromJson(_jsonPayload);
    }
  }

  // Runs [load], and describes a failure as a [StacLoadError] for [source].
  static Future<StacTheme?> _describeFailure(
    String source,
    Future<StacTheme?> Function() load,
  ) async {
    try {
      return await load();
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(
        StacLoadError.from(error, stackTrace, type: 'theme', source: source),
        stackTrace,
      );
    }
  }

  /// Whether [other] reads its theme from the same source.
  ///
  /// [StacApp] uses this to resolve a theme again only when its source
  /// changes. Cloud themes compare by [name] and network themes by their
  /// request, so rebuilding with an equal theme doesn't fetch it again. DSL
  /// and JSON themes compare by identity.
  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! StacAppTheme || other._source != _source) return false;
    return switch (_source) {
      _ThemeSource.dsl => identical(other._dslTheme, _dslTheme),
      _ThemeSource.cloud => other.name == name,
      _ThemeSource.network => other._requestKey == _requestKey,
      _ThemeSource.json => identical(other._jsonPayload, _jsonPayload),
    };
  }

  @override
  int get hashCode => switch (_source) {
    _ThemeSource.dsl => Object.hash(_source, identityHashCode(_dslTheme)),
    _ThemeSource.cloud => Object.hash(_source, name),
    _ThemeSource.network => Object.hash(_source, _requestKey),
    _ThemeSource.json => Object.hash(_source, identityHashCode(_jsonPayload)),
  };

  String? get _requestKey {
    final request = _request;
    if (request == null) return null;
    return StacNetworkService.encodeRequest(request.toJson());
  }

  /// Fetches a theme from the `/themes` endpoint by [themeName].
  ///
  /// Throws if the request fails. Returns `null` if the payload is
  /// malformed.
  static Future<StacTheme?> fromCloud({required String themeName}) async {
    final response = await StacCloud.fetchTheme(themeName: themeName);
    if (response == null) {
      return null;
    }

    final rawData = response.data;
    if (rawData is! Map<String, dynamic>) {
      return null;
    }

    final themePayload = _themeJsonDynamicToMap(rawData['stacJson']);
    if (themePayload == null) {
      return null;
    }

    return StacTheme.fromJson(themePayload);
  }

  /// Fetches a theme over HTTP using a [StacNetworkRequest].
  ///
  /// Mirrors [Stac.fromNetwork], allowing callers to reuse existing request
  /// builders and middleware.
  static Future<StacTheme?> fromNetwork({
    required BuildContext context,
    required StacNetworkRequest request,
  }) async {
    final response = await StacNetworkService.request(context, request);
    if (response == null) {
      return null;
    }

    return fromJson(response.data);
  }

  /// Creates a [StacTheme] from raw JSON payloads.
  ///
  /// Accepts either a `Map<String, dynamic>` or a JSON `String`. Returns `null`
  /// when the payload cannot be parsed into a valid [StacTheme].
  static StacTheme? fromJson(dynamic payload) {
    final themePayload = _themeJsonDynamicToMap(payload);
    if (themePayload == null) {
      return null;
    }
    return StacTheme.fromJson(themePayload);
  }

  static Map<String, dynamic>? _themeJsonDynamicToMap(dynamic payload) {
    if (payload == null) {
      return null;
    }
    if (payload is Map<String, dynamic> && payload['stacJson'] != null) {
      return _themeJsonDynamicToMap(payload['stacJson']);
    }
    if (payload is Map<String, dynamic>) {
      return payload;
    }
    if (payload is String) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      } catch (e) {
        Log.w('Unexpected error parsing theme JSON: $e');
        return null;
      }
    }
    return null;
  }
}

enum _ThemeSource { dsl, cloud, network, json }
