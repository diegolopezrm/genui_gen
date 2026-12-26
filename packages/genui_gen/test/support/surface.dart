import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart' as v1_0;
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The id of the surface every test renders.
const String surfaceId = 'main';

/// The id of the catalog every test renders against.
const String catalogId = 'dev.dlsoft.genui_gen.test';

/// The protocol versions a generated component works on, for a widget test
/// that has to pass on both.
///
/// The two spell a data binding and a function call differently, so such a
/// test writes them with [bound] and [calling].
final ValueVariant<A2uiProtocolVersion> protocolVersions = ValueVariant({
  A2uiProtocolVersion.v0_9,
  A2uiProtocolVersion.v1_0,
});

/// A data binding to [path], as [version] spells it.
Map<String, Object?> bound(String path, A2uiProtocolVersion version) => {
  version == A2uiProtocolVersion.v1_0 ? '@path' : 'path': path,
};

/// A call to [function], as [version] spells it.
Map<String, Object?> calling(
  String function,
  Map<String, Object?> args,
  A2uiProtocolVersion version,
) => {
  version == A2uiProtocolVersion.v1_0 ? '@call' : 'call': function,
  'args': args,
};

/// A catalog of [components] and [functions], next to the basic ones of
/// protocol [version].
CatalogImplementation testCatalog({
  List<ComponentImplementation> components = const [],
  List<FunctionImplementation> functions = const [],
  A2uiProtocolVersion version = A2uiProtocolVersion.v0_9,
}) =>
    (version == A2uiProtocolVersion.v1_0
            ? v1_0.basicCatalog()
            : v0_9.basicCatalog())
        .derive(
          catalogId: catalogId,
          addComponents: components,
          addFunctions: functions,
        );

/// A message without its `version`, which [TestSurface] fills in with the one
/// of its catalog.
Map<String, Object?> _message(String kind, Map<String, Object?> body) => {
  kind: {'surfaceId': surfaceId, ...body},
};

/// An `updateComponents` message.
Map<String, Object?> components(List<Map<String, Object?>> components) =>
    _message('updateComponents', {'components': components});

/// An `updateDataModel` message.
Map<String, Object?> data(Object? value, {String path = '/'}) =>
    _message('updateDataModel', {'path': path, 'value': value});

/// One surface, rendered from the messages sent to it.
class TestSurface {
  TestSurface._(this._tester, CatalogImplementation catalog)
    : _version = catalog.protocolVersion!,
      processor = MessageProcessor<ComponentImplementation>(
        catalogs: [catalog],
        defaultVersion: catalog.protocolVersion!,
      );

  final WidgetTester _tester;
  final A2uiProtocolVersion _version;

  /// The processor the messages go through.
  final MessageProcessor<ComponentImplementation> processor;

  /// The actions the surface dispatched.
  final List<A2uiRendererAction> actions = [];

  /// The errors reported on the surface's `onError`.
  final List<A2uiRendererError> errors = [];

  /// The surface.
  SurfaceModel<ComponentImplementation> get model =>
      processor.model.getSurface(surfaceId)!;

  /// The data model value at [path].
  Object? read(String path) => model.dataModel.get(path);

  void _process(List<Map<String, Object?>> messages) =>
      processor.processMessages(
        AgentToRendererMessagePayload.fromJson([
          for (final Map<String, Object?> message in messages)
            {'version': _version.jsonValue, ...message},
        ], protocolVersion: _version),
      );

  /// Processes [messages] and pumps a frame.
  Future<void> send(List<Map<String, Object?>> messages) async {
    _process(messages);
    await _tester.pump();
  }

  /// Creates a surface on [catalog] with [initialData] and [root] and its
  /// [others], and pumps it.
  static Future<TestSurface> pump(
    WidgetTester tester,
    CatalogImplementation catalog,
    List<Map<String, Object?>> parts, {
    Object? initialData,
  }) async {
    final surface = TestSurface._(tester, catalog);
    final SurfaceGroupModel<ComponentImplementation> group =
        surface.processor.model;
    group.onAction.subscribe(surface.actions.add);
    group.onSurfaceCreated.subscribe(
      (model) => model.onError.subscribe(surface.errors.add),
    );
    addTearDown(group.dispose);
    surface._process([
      _message('createSurface', {'catalogId': catalog.id}),
      if (initialData != null) data(initialData),
      components(parts),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: A2uiSurface(surface: surface.model)),
      ),
    );
    return surface;
  }
}
