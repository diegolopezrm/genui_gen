import 'package:a2ui_flutter/basic_catalog.dart' as v1_0;
import 'package:a2ui_flutter/v0_9/basic_catalog.dart' as v0_9;
import 'package:flutter_test/flutter_test.dart';
import 'package:genui_gen/genui_gen.dart';
import 'package:genui_gen/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'support/surface.dart';

/// A component whose example puts a basic `Text` inside it, so the surface
/// resolves a basic component of the catalog's own protocol version too.
final GenUiComponent _frame = GenUiComponent(
  name: 'Frame',
  schema: GenUiSchemas.component(
    description: 'A frame around one child.',
    properties: {'child': GenUiSchemas.componentId()},
    required: ['child'],
  ),
  examples: [
    r'''
[
  {"id": "root", "component": "Frame", "child": "inside"},
  {"id": "inside", "component": "Text", "text": "Framed"}
]''',
  ],
  builder: (context, node, props, buildChild) => DecoratedBox(
    decoration: BoxDecoration(border: Border.all()),
    child: switch (props.child('child')) {
      final child? => buildChild(child),
      null => null,
    },
  ),
);

/// A control, whose example binds its value as the builder writes it: a literal
/// would leave the control read-only.
final GenUiComponent _toggle = GenUiComponent(
  name: 'Toggle',
  schema: GenUiSchemas.component(
    description: 'A switch.',
    properties: {'value': GenUiSchemas.boolean()},
    required: ['value'],
  ),
  examples: [
    '[{"id": "root", "component": "Toggle", "value": {"path": "/value"}}]',
  ],
  builder: (context, node, props, buildChild) => Switch(
    value: props.boolean('value') ?? false,
    onChanged: genUiWriter<bool>(context, props, 'value'),
  ),
);

Future<void> _pump(
  WidgetTester tester,
  CatalogImplementation catalog, [
  GenUiComponent? component,
]) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: GenUiExampleSurface(
          catalog: catalog,
          component: component ?? _frame,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('GenUiExampleSurface', () {
    testWidgets('renders an example on a v0.9 catalog', (tester) async {
      await _pump(
        tester,
        v0_9.basicCatalog().derive(
          catalogId: 'dev.dlsoft.v0_9',
          addComponents: [_frame],
        ),
      );

      expect(find.text('Framed'), findsOneWidget);
    });

    testWidgets('renders an example on a v1.0 catalog, in v1.0 messages', (
      tester,
    ) async {
      // A v0.9 message would be refused here: a surface cannot mix protocol
      // versions with its catalog.
      await _pump(
        tester,
        v1_0.basicCatalog().derive(
          catalogId: 'dev.dlsoft.v1_0',
          addComponents: [_frame],
        ),
      );

      expect(find.text('Framed'), findsOneWidget);
    });

    testWidgets('a control in an example works', (tester) async {
      await _pump(
        tester,
        testCatalog(
          components: [_toggle],
          version: protocolVersions.currentValue!,
        ),
        _toggle,
      );

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    }, variant: protocolVersions);
  });
}
