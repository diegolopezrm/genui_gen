// The README says the generated components render on a v1.0 catalog as well as
// on a v0.9 one, with nothing to regenerate. This is that claim: the same
// catalog the app draws in v0.9, composed over the v1.0 basic catalog and sent
// what a v1.0 agent sends.

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:a2ui_flutter/basic_catalog.dart';
import 'package:example/genui_catalog.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui_gen/genui_gen.dart';
import 'package:genui_gen/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'support/surface.dart' show JsonMap, surfaceId;

final CatalogImplementation _basic = basicCatalog();

final CatalogImplementation _catalog = _basic.derive(
  catalogId: genUiCatalog.id,
  addComponents: genUiCatalogItems,
  addFunctions: genUiCatalogFunctions,
  instructions: genUiExampleInstructions(
    genUiCatalogItems,
    protocolVersion: _basic.protocolVersion,
  ),
);

/// Renders [components] the way a v1.0 agent may send them: in the message
/// that creates the surface, next to the [dataModel] they read.
Future<SurfaceModel<ComponentImplementation>> _pump(
  WidgetTester tester,
  List<JsonMap> components, {
  JsonMap dataModel = const {},
}) async {
  final processor = MessageProcessor<ComponentImplementation>(
    catalogs: [_catalog],
    defaultVersion: A2uiProtocolVersion.v1_0,
  );
  addTearDown(processor.dispose);
  processor.processMessages(<String, Object?>{
    'version': '1.0',
    'createSurface': {
      'surfaceId': surfaceId,
      'catalogId': _catalog.id,
      'dataModel': dataModel,
      'components': components,
    },
  });
  final SurfaceModel<ComponentImplementation> surface = processor.model
      .getSurface(surfaceId)!;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: A2uiSurface(surface: surface)),
    ),
  );
  await tester.pumpAndSettle();
  return surface;
}

void main() {
  testWidgets('a bound value is read, and written back', (tester) async {
    final surface = await _pump(
      tester,
      [
        {
          'id': 'root',
          'component': 'PreferenceRow',
          'label': {'@path': '/settings/name'},
          'enabled': {'@path': '/settings/notify'},
        },
      ],
      dataModel: {
        'settings': {'name': 'Weekly summary', 'notify': false},
      },
    );
    expect(find.text('Weekly summary'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(surface.dataModel.get('/settings/notify'), isTrue);
  });

  testWidgets('a generated function computes with a bound argument', (
    tester,
  ) async {
    final surface = await _pump(
      tester,
      [
        {
          'id': 'root',
          'component': 'ProductCard',
          'title': {
            '@call': 'shortenName',
            'args': {
              'name': {'@path': '/author'},
            },
          },
          'price': {'@path': '/price'},
        },
      ],
      dataModel: {'author': 'Ada Lovelace', 'price': 12.5},
    );
    expect(find.text('AL'), findsOneWidget);
    // Not the zero a price that never arrived would show.
    expect(find.textContaining('12.50'), findsOneWidget);

    surface.dataModel.set('/author', 'Grace Hopper');
    await tester.pumpAndSettle();
    expect(find.text('GH'), findsOneWidget);
  });

  testWidgets('a rule holds the field to it', (tester) async {
    await _pump(
      tester,
      [
        {
          'id': 'root',
          'component': 'LabeledField',
          'label': 'Email',
          'value': {'@path': '/email'},
          'checks': [
            {
              'condition': {
                '@call': 'required',
                'args': {
                  'value': {'@path': '/email'},
                },
              },
              'message': 'An email, please.',
            },
          ],
        },
      ],
      dataModel: {'email': ''},
    );
    expect(find.text('An email, please.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'ada@example.com');
    await tester.pumpAndSettle();
    expect(find.text('An email, please.'), findsNothing);
  });

  test('the agent is shown the examples in v1.0', () {
    final String instructions = _catalog.instructions!;
    expect(instructions, contains('"enabled":{"@path":"/enabled"}'));
    expect(instructions, isNot(contains('{"path":')));
  });

  testWidgets('every generated component survives what its schema allows', (
    tester,
  ) async {
    final findings = await genUiFuzz(
      catalog: _catalog,
      pump: tester.pumpWidget,
    );
    expect(
      findings,
      isEmpty,
      reason:
          '${genUiFuzzSummary(findings)}\n\n'
          '${findings.take(10).join('\n\n')}',
    );
  }, timeout: const Timeout(Duration(minutes: 5)));
}
