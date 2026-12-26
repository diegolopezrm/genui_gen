import 'package:a2ui_core/a2ui_core.dart';

import '../surface_graph.dart';

/// What a recording shows where a value it must not keep would be.
const String _redacted = '[redacted]';

/// Where a word can start or end: anywhere but between two letters or digits.
const String _edge = r'(?<![\p{L}\p{N}](?=[\p{L}\p{N}]))';

/// Takes the values at some data model paths out of what a recording keeps.
///
/// Everything it is given is changed in place, so it has to be a copy.
class Redaction {
  /// Creates a redaction of the values at [paths], which are JSON Pointers.
  Redaction(Iterable<String> paths) : _paths = paths.map(_segmentsOf).toList();

  final List<List<String>> _paths;

  /// The texts the redacted paths have held, less the ones too short to look
  /// for once they are gone: they are mostly the first letters of the others.
  final Set<String> _held = <String>{};

  /// Redacts [value], the contents of a data model.
  Object? data(Object? value) {
    _held.addAll(_textsIn(value).where((String text) => text.length > 2));
    return _at(const <String>[], value);
  }

  /// Redacts [json], a message from the agent.
  Map<String, Object?> message(Map<String, Object?> json) {
    // In v1.0 a surface may be created with its data in it.
    if (json['createSurface'] case final Map<String, Object?> surface) {
      if (surface['dataModel'] case final Object value) {
        surface['dataModel'] = _at(const <String>[], value);
      }
    }
    if (json['updateDataModel'] case final Map<String, Object?> update) {
      // Without a value the message deletes what is there.
      if (update['value'] case final Object value) {
        update['value'] = _at(_segmentsOf('${update['path'] ?? ''}'), value);
      }
    }
    return json;
  }

  /// Redacts [json], an action or an error from [surface], which is `null`
  /// when it was deleted before the event got here.
  Map<String, Object?> event(
    Map<String, Object?> json,
    SurfaceModel<ComponentApi>? surface,
  ) {
    if (_paths.isEmpty) return json;
    switch (json) {
      case {'action': final Map<String, Object?> action}:
        if (surface != null) _blankReads(action, surface);
        _blankTexts(action, surface, const <String>{
          'name',
          'surfaceId',
          'sourceComponentId',
          'catalogId',
          'timestamp',
        });
      case {'error': final Map<String, Object?> error}:
        _blankTexts(error, surface, const <String>{
          'code',
          'surfaceId',
          'functionCallId',
          'path',
        });
    }
    return json;
  }

  /// Blanks what [action] read from a redacted path, going by its definition.
  ///
  /// A date a function formatted, or a yes or no, cannot be told from any
  /// other by looking at it.
  void _blankReads(
    Map<String, Object?> action,
    SurfaceModel<ComponentApi> surface,
  ) {
    final ComponentModel? source = surface.componentsModel.get(
      '${action['sourceComponentId']}',
    );
    if (source == null) return;
    final graph = GenUiSurfaceGraph.of(surface);
    bool reads(Object? written) => _reads(
      written,
      (String path) => _segmentsOf(graph.resolveFor(source.id, path)),
    );

    for (final event in _eventsNamed(action['name'], source.properties)) {
      if (action.containsKey('userMessage') && reads(event['userMessage'])) {
        action['userMessage'] = _redacted;
      }
      final Object? sent = action['context'];
      final Object? written = event['context'];
      if (sent is Map<String, Object?> && written is Map<Object?, Object?>) {
        sent.updateAll(
          (String key, Object? value) =>
              reads(written[key]) ? _redacted : value,
        );
      }
    }
  }

  /// The events called [name] in [written], the properties of a component.
  static Iterable<Map<Object?, Object?>> _eventsNamed(
    Object? name,
    Object? written,
  ) sync* {
    if (written is Map<Object?, Object?>) {
      if (written['name'] == name) yield written;
      for (final Object? value in written.values) {
        yield* _eventsNamed(name, value);
      }
    } else if (written is List<Object?>) {
      for (final Object? item in written) {
        yield* _eventsNamed(name, item);
      }
    }
  }

  /// Whether [written] reads a redacted path, or an object that has one in it.
  ///
  /// Both ways of writing a binding count, whatever the protocol version, and
  /// so does a `${...}` inside a text.
  bool _reads(Object? written, List<String> Function(String path) resolve) {
    switch (written) {
      case {'path': final String path} || {'@path': final String path}:
        final List<String> at = resolve(path);
        return _paths.any((List<String> redacted) => _meet(at, redacted));
      case final Map<Object?, Object?> map:
        return map.values.any((Object? value) => _reads(value, resolve));
      case final List<Object?> list:
        return list.any((Object? item) => _reads(item, resolve));
      case final String text when text.contains(r'${'):
        try {
          return ExpressionParser()
              .parse(text)
              .any((Object? part) => part is Map && _reads(part, resolve));
        } on A2uiError {
          // No telling what it reads.
          return true;
        }
      default:
        return false;
    }
  }

  /// Blanks the texts of the redacted paths wherever [body] repeats them,
  /// leaving its [names] alone.
  ///
  /// This is for what no definition explains: the message of an error, and
  /// what a component written by hand sends.
  void _blankTexts(
    Map<String, Object?> body,
    SurfaceModel<ComponentApi>? surface,
    Set<String> names,
  ) {
    final Set<String> texts = <String>{
      ..._held,
      ..._textsIn(surface?.dataModel.get('/')),
    };
    body.updateAll((String key, Object? value) {
      if (names.contains(key)) return value;
      // With the surface gone there is no definition left to go by.
      return surface == null ? _redacted : _without(texts, value);
    });
  }

  /// The texts and numbers [data] has at the redacted paths.
  Set<String> _textsIn(Object? data) {
    final texts = <String>{};
    void add(Object? value) {
      switch (value) {
        case final Map<Object?, Object?> map:
          map.values.forEach(add);
        case final List<Object?> list:
          list.forEach(add);
        case String() || num():
          texts.add('$value'.trim());
      }
    }

    for (final List<String> path in _paths) {
      add(path.fold<Object?>(data, _child));
    }
    return texts..remove('');
  }

  /// [value] with each of [texts] in it blanked.
  static Object? _without(Set<String> texts, Object? value) {
    switch (value) {
      case final String text:
        final List<String> found = texts.where(text.contains).toList()
          // The longest first, or a name would be taken out of the email it
          // is in and leave the rest of it.
          ..sort((String a, String b) => b.length.compareTo(a.length));
        if (found.isEmpty) return text;
        // As whole words, or a single letter would leave nothing to read.
        final String any = found.map(RegExp.escape).join('|');
        return text.replaceAll(
          RegExp('$_edge(?:$any)$_edge', unicode: true),
          _redacted,
        );
      case num():
        return texts.contains('$value') ? _redacted : value;
      case final Map<Object?, Object?> map:
        return <String, Object?>{
          for (final entry in map.entries)
            '${entry.key}': _without(texts, entry.value),
        };
      case final List<Object?> list:
        return <Object?>[for (final item in list) _without(texts, item)];
      default:
        return value;
    }
  }

  /// [value], which the data model has at [at], with the redacted paths
  /// blanked.
  Object? _at(List<String> at, Object? value) {
    if (at.isEmpty && value is Map<String, Object?>) {
      // One by one, so that redacting the root still leaves an object, which
      // is what a data model has to be.
      return value
        ..updateAll((String key, Object? child) => _at(<String>[key], child));
    }
    for (final List<String> path in _paths) {
      if (!_meet(at, path)) continue;
      if (path.length <= at.length) return _redacted;
      _blank(value, path.sublist(at.length));
    }
    return value;
  }

  /// Whether one of [at] and [path] is inside the other, or they are the same.
  ///
  /// [at] may have a [genUiRowWildcard] in it, which is any row.
  static bool _meet(List<String> at, List<String> path) {
    for (var i = 0; i < at.length && i < path.length; i++) {
      if (at[i] != path[i] && at[i] != genUiRowWildcard) return false;
    }
    return true;
  }

  static void _blank(Object? node, List<String> path) {
    final Object? holder = path.take(path.length - 1).fold(node, _child);
    final String last = path.last;
    if (holder is Map<String, Object?> && holder.containsKey(last)) {
      holder[last] = _redacted;
    } else if (holder is List<Object?>) {
      if (_indexIn(holder, last) case final int index) {
        holder[index] = _redacted;
      }
    }
  }

  static Object? _child(Object? node, String segment) {
    if (node is Map<String, Object?>) return node[segment];
    if (node is List<Object?>) {
      if (_indexIn(node, segment) case final int index) return node[index];
    }
    return null;
  }

  static int? _indexIn(List<Object?> list, String segment) {
    final int? index = int.tryParse(segment);
    return index != null && index >= 0 && index < list.length ? index : null;
  }

  /// The segments of [pointer], read as a2ui_core reads a path.
  static List<String> _segmentsOf(String pointer) => <String>[
    for (final String segment in pointer.split('/'))
      if (segment.isNotEmpty)
        segment.replaceAll('~1', '/').replaceAll('~0', '~'),
  ];
}
