import 'dart:convert';

import 'package:a2ui_core/a2ui_core.dart';

/// The protocol version a surface drawing on [catalog] speaks: the one the
/// catalog declares, or v0.9, which a catalog that declares none is read as.
///
/// The basic catalog of `package:a2ui_flutter/basic_catalog.dart` declares
/// v1.0, the one of `package:a2ui_flutter/v0_9/basic_catalog.dart` v0.9, and
/// a catalog derived from either keeps it.
A2uiProtocolVersion protocolVersionOf(
  Catalog<ComponentApi, FunctionApi> catalog,
) => catalog.protocolVersion ?? A2uiProtocolVersion.v0_9;

/// The key that makes an object a data binding in [version].
String bindingKeyIn(A2uiProtocolVersion version) =>
    version.isAtLeast(A2uiProtocolVersion.v1_0) ? '@path' : 'path';

/// The components of [example], ready for a message in [version].
Object? decodeExample(String example, A2uiProtocolVersion version) =>
    spelledFor(jsonDecode(example), version);

/// [json], written the way v0.9 spells a data binding and a function call,
/// with both spelled the way [version] does.
///
/// Examples are written once and a component can go in a catalog of either
/// version, so what is `{"path": "/x"}` and `{"call": "f"}` in them becomes
/// `{"@path": "/x"}` and `{"@call": "f"}` for v1.0. The template of a list has
/// a `path` too, next to its `componentId`, and v1.0 left that one as it was.
Object? spelledFor(Object? json, A2uiProtocolVersion version) =>
    version.isAtLeast(A2uiProtocolVersion.v1_0) ? _spelledForV1(json) : json;

Object? _spelledForV1(Object? node) => switch (node) {
  {'path': final String path} when node.length == 1 => <String, Object?>{
    '@path': path,
  },
  {'call': final String name} when node.keys.every(_callKeys.contains) =>
    <String, Object?>{
      '@call': name,
      if (node['args'] case final Map<Object?, Object?> args)
        'args': _valuesForV1(args),
    },
  final Map<Object?, Object?> map => _valuesForV1(map),
  final List<Object?> list => <Object?>[
    for (final Object? item in list) _spelledForV1(item),
  ],
  _ => node,
};

/// [map] with each value spelled for v1.0. Its keys are names, so an argument
/// called `path` stays one.
Map<String, Object?> _valuesForV1(Map<Object?, Object?> map) =>
    <String, Object?>{
      for (final MapEntry(:key, :value) in map.entries)
        '$key': _spelledForV1(value),
    };

/// Everything a v0.9 function call may hold. v1.0 has no `returnType`.
const Set<String> _callKeys = {'call', 'args', 'returnType'};
