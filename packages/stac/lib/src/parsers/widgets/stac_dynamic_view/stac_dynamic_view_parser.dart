import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:stac/src/framework/framework.dart';
import 'package:stac/src/parsers/core/stac_widget_parser.dart';
import 'package:stac/src/services/stac_network_service.dart';
import 'package:stac/src/utils/keyed_future_builder.dart';
import 'package:stac_core/stac_core.dart';
import 'package:stac_framework/stac_framework.dart';
import 'package:stac_logger/stac_logger.dart';
import 'package:stac/src/utils/placeholders.dart';
import 'package:stac/src/utils/variable_resolver.dart';

class StacDynamicViewParser extends StacParser<StacDynamicView> {
  const StacDynamicViewParser();

  @override
  String get type => WidgetType.dynamicView.name;

  @override
  StacDynamicView getModel(Map<String, dynamic> json) {
    return StacDynamicView.fromJson(json);
  }

  @override
  Widget parse(BuildContext context, StacDynamicView model) {
    final prepared = StacNetworkService.prepare(context, model.request);
    return KeyedFutureBuilder<Response?>(
      futureKey: prepared.key,
      createFuture: () => _fetchData(prepared.send),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return model.loaderWidget.parse(context) ??
              const Center(child: CircularProgressIndicator());
        } else if (snapshot.hasError) {
          Log.e(snapshot.error);
          return model.errorWidget.parse(context) ?? const SizedBox();
        } else if (snapshot.hasData) {
          final response = snapshot.data;
          if (response != null) {
            try {
              // Handle the response data based on its type
              dynamic responseData;
              if (response.data is String) {
                responseData = jsonDecode(response.data);
              } else if (response.data is Map) {
                responseData = response.data;
              } else {
                responseData = response.data;
              }

              final targetPath = model.targetPath;
              final hasTargetPath = targetPath?.isNotEmpty ?? false;
              final data = hasTargetPath
                  ? _textValue(responseData, targetPath!)
                  : responseData;
              // A target that selects an explicit null still gives the
              // template a context, so `{resultTarget: null}` renders as empty
              // text. A path that isn't in the response renders nothing.
              final hasData = hasTargetPath
                  ? !identical(data, _missingPath)
                  : data != null;

              Log.d("data: $data");

              if (hasData) {
                // Check if data is an empty list and we have an empty template
                if (_isEmptyList(data) && model.emptyTemplate != null) {
                  Log.d("Data is empty list, using empty template");
                  return model.emptyTemplate.parse(context) ?? const SizedBox();
                }

                // Prepare data for template based on resultTarget
                final dataForTemplate =
                    (model.resultTarget?.isNotEmpty ?? false)
                    ? {model.resultTarget: data}
                    : (data ?? const <String, dynamic>{});

                // Apply the data to the template
                final renderedTemplate = _applyDataToTemplate(
                  model.template ?? StacSizedBox(),
                  dataForTemplate,
                  model.resultTarget ?? "",
                );
                return Stac.fromJson(renderedTemplate, context) ??
                    const SizedBox();
              }
            } catch (e) {
              Log.e('Error parsing API response: $e');
              return model.errorWidget.parse(context) ?? const SizedBox();
            }
          }
          return const SizedBox();
        } else {
          return const SizedBox();
        }
      },
    );
  }

  Future<Response?> _fetchData(Future<Response?> Function() send) async {
    try {
      return await send();
    } catch (e) {
      Log.e('Error fetching dynamic content: $e');
      rethrow;
    }
  }

  Map<String, dynamic> _applyDataToTemplate(
    StacWidget currentTemplate,
    dynamic data,
    String resultTarget,
  ) {
    // Deep copy template to avoid modifying the original
    Map<String, dynamic> resolvedTemplateJson = currentTemplate.toJson();

    // Whether the response itself expands itemTemplate. Only then is that
    // subtree left for the item pass; when no list is iterated it stays in
    // the template and its placeholders need this pass.
    final expandsItems = resultTarget.isNotEmpty
        ? data is Map && data[resultTarget] is List
        : data is List;

    // Process the outer template before rendered items are attached, so text
    // inserted from the response isn't scanned a second time in those items.
    if (data is Map) {
      // Ensure it's Map<dynamic, dynamic> for _processTemplateRecursively
      final Map<dynamic, dynamic> mapDataContext = Map<dynamic, dynamic>.from(
        data,
      );
      _processTemplateRecursively(
        resolvedTemplateJson,
        mapDataContext,
        skipItemTemplate: expandsItems,
      );
    } else {
      Log.d(
        "Overall dataContext is not a Map, skipping final placeholder processing for the main template structure. DataContext: $data",
      );
    }

    // Check for list processing with itemTemplate. A template built with the
    // DSL's toJson has `"itemTemplate": null` when it has none.
    if (resolvedTemplateJson['itemTemplate'] is Map) {
      dynamic listForIteration;
      final String itemTemplateKey = 'itemTemplate';
      // Ensure itemTemplateActual is correctly typed.
      final itemTemplateActual =
          resolvedTemplateJson[itemTemplateKey] as Map<String, dynamic>;

      if (resultTarget.isNotEmpty &&
          data is Map &&
          data.containsKey(resultTarget) &&
          data[resultTarget] is List) {
        listForIteration = data[resultTarget];
      } else if (resultTarget.isEmpty && data is List) {
        listForIteration = data;
      }

      if (listForIteration != null) {
        // Check if the list is empty
        if (listForIteration is List && listForIteration.isEmpty) {
          Log.d(
            "List for iteration is empty, removing itemTemplate and children",
          );
          resolvedTemplateJson.remove(itemTemplateKey);
          // Clear children or set to empty list
          resolvedTemplateJson['children'] = [];
          return resolvedTemplateJson;
        }

        resolvedTemplateJson.remove(
          itemTemplateKey,
        ); // Remove from outer template structure
        final processedChildItems = <Map<String, dynamic>>[];

        for (final singleRawItem in listForIteration) {
          // Removed unnecessary cast
          if (singleRawItem is Map) {
            final itemSpecificDataContext = resultTarget.isNotEmpty
                ? {resultTarget: singleRawItem}
                : singleRawItem;

            final processedChild = _applyDataToItem(
              itemTemplateActual,
              itemSpecificDataContext,
            );
            processedChildItems.add(processedChild);
          } else {
            Log.w("Item in list is not a Map, skipping: $singleRawItem");
          }
        }

        if (!resolvedTemplateJson.containsKey('children')) {
          resolvedTemplateJson['children'] = [];
        }
        if (resolvedTemplateJson['children'] is List) {
          (resolvedTemplateJson['children'] as List).addAll(
            processedChildItems,
          );
        } else {
          Log.w(
            "Template has 'children' but it's not a List. Overwriting with processed items.",
          );
          resolvedTemplateJson['children'] = processedChildItems;
        }
      } else {
        Log.d(
          "itemTemplate found but no list to iterate in dataContext. Template: $currentTemplate, DataContext: $data",
        );
      }
    }

    return resolvedTemplateJson;
  }

  Map<String, dynamic> _applyDataToItem(
    Map<String, dynamic> template,
    Map<dynamic, dynamic> item,
  ) {
    final result = jsonDecode(jsonEncode(template)) as Map<String, dynamic>;

    // Process each key in the template
    _processTemplateRecursively(result, item);

    return result;
  }

  // A path the response doesn't have, as opposed to one whose value is null.
  static const Object _missingPath = Object();

  // The response value at [path]: a key that is [path] itself, or a path into
  // the response such as `user.name` or `matrix[0][1]`. The response can be a
  // list, so a numeric path selects its item at that index.
  static Object? _responseValue(Object? data, String path) =>
      data is Map && data.containsKey(path) ? data[path] : readPath(data, path);

  // Like [_responseValue], but tells a missing path apart from a value that
  // is null, so text can leave the latter's placeholder for the state pass.
  static Object? _textValue(Object? data, String path) =>
      data is Map && data.containsKey(path)
      ? data[path]
      : readPath(data, path, orElse: _missingPath);

  // The entries a widget binds from state through its `items` placeholder.
  static List<dynamic>? _boundItems(Object? items) {
    if (items is List) return items;
    final path = items is String ? singlePlaceholder(items) : null;
    if (path == null) return null;
    final value = registryValue(StacRegistry.instance, path);
    return value is List ? value : null;
  }

  dynamic _processTemplateRecursively(
    dynamic template,
    Map<dynamic, dynamic> data, {
    bool? skipItemTemplate,
    Object? Function(String path)? textLookup,
  }) {
    if (template is Map) {
      for (final key in template.keys.toList()) {
        final value = template[key];

        // A response list fills this itemTemplate from each entry, so leave it
        // for the item pass. Otherwise the outer pass still resolves it. For
        // nested templates, a widget with `items` binds its own template.
        if (key == 'itemTemplate') {
          if (skipItemTemplate ?? template['items'] != null) continue;
          final bound = _boundItems(template['items']);
          if (bound != null) {
            // An entry's own field wins; the response is only a fallback.
            _processTemplateRecursively(
              value,
              data,
              textLookup: (path) {
                for (final item in bound) {
                  if (_responseValue(item, path) != null) return _missingPath;
                }
                return _textValue(data, path);
              },
            );
            continue;
          }
        }

        if (value is String) {
          // A condition reads each response value as one value, so text such
          // as `in stock` can't break the expression. Placeholders the
          // response has no value for are filled from state later.
          if (isExpressionEntry(template, '$key')) {
            template[key] = fillExpression(
              value,
              (path) => _responseValue(data, path),
            );
            continue;
          }
          // A value that is exactly one placeholder for a list or map, such
          // as `"items": "{{users}}"`, takes that list or map.
          final whole = singlePlaceholder(value);
          if (whole != null) {
            final dataValue = _responseValue(data, whole);
            if (dataValue is List || dataValue is Map) {
              template[key] = dataValue;
              continue;
            }
          }
          // Check if the string contains any placeholders
          if (value.contains('{{') && value.contains('}}')) {
            // Scan the original text once, so text inserted from the response
            // isn't processed again. An explicit null becomes empty text; a
            // missing path keeps its placeholder for the state pass. Conditions
            // are filled above, so `{{field}} == null` still evaluates to true.
            template[key] = value.replaceAllMapped(placeholderPattern, (match) {
              final path = match.group(1)!.trim();
              final dataValue = textLookup != null
                  ? textLookup(path)
                  : _textValue(data, path);
              if (identical(dataValue, _missingPath)) return match.group(0)!;
              return dataValue?.toString() ?? '';
            });
          }
        } else if (value is Map || value is List) {
          // Recursively process nested maps and lists
          _processTemplateRecursively(value, data);
        }
      }
    } else if (template is List) {
      for (int i = 0; i < template.length; i++) {
        _processTemplateRecursively(template[i], data);
      }
    }
    return template;
  }

  /// Helper method to check if the data represents an empty list.
  /// This method checks various scenarios:
  /// 1. Direct empty list
  /// 2. Empty list at the target path (if resultTarget is specified)
  /// 3. Empty list in nested data structures
  bool _isEmptyList(dynamic data) {
    // Direct empty list check
    if (data is List && data.isEmpty) {
      return true;
    }

    // If data is a Map, check if it contains empty lists
    if (data is Map) {
      // Check all values in the map for empty lists
      for (final value in data.values) {
        if (value is List && value.isEmpty) {
          return true;
        }
        // Recursively check nested maps
        if (value is Map && _isEmptyList(value)) {
          return true;
        }
      }
    }

    return false;
  }
}
