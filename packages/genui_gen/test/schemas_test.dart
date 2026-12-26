import 'package:a2ui_core/a2ui_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui_gen/genui_gen.dart';

import 'support/surface.dart';

/// Records the props a2ui_core resolved for it, and renders its children.
final class _Probe {
  ComponentProps? props;

  late final ComponentImplementation implementation = ComponentImplementation(
    name: 'Probe',
    schema: GenUiSchemas.component(
      description: 'Every shape a generated property can take.',
      properties: {
        'text': GenUiSchemas.string(),
        'size': GenUiSchemas.string(enumValues: ['small', 'large']),
        'count': GenUiSchemas.number(),
        'on': GenUiSchemas.boolean(),
        'tags': GenUiSchemas.stringList(),
        'values': GenUiSchemas.list(items: S.number()),
        'item': GenUiSchemas.object(
          literal: S.object(
            properties: {'label': S.string()},
            required: ['label'],
          ),
        ),
        'child': GenUiSchemas.componentId(),
        'ids': GenUiSchemas.componentIdList(),
        'rows': GenUiSchemas.childList(),
        'onTap': GenUiSchemas.action(),
        'checks': GenUiSchemas.checks(),
      },
    ),
    builder: (context, node, props, buildChild) {
      this.props = props;
      return Column(
        children: [
          if (props.child('child') case final child?) buildChild(child),
          ...props.children('ids').map(buildChild),
          ...props.children('rows').map(buildChild),
        ],
      );
    },
  );
}

Map<String, Object?> _text(String id, Object? text) => {
  'id': id,
  'component': 'Text',
  'text': text,
};

/// A value for each property of the [_Probe] that takes one.
const Map<String, Object?> _values = {
  'text': 'Hello',
  'size': 'large',
  'count': 3,
  'on': true,
  'tags': ['a', 'b'],
  'values': [1, 2.5],
  'item': {'label': 'Milk'},
};

/// What a v[version] surface answers to a [_Probe] with [properties], or null
/// when it takes it.
A2uiError? _rejection(
  A2uiProtocolVersion version,
  Map<String, Object?> properties,
) {
  final processor = MessageProcessor<ComponentImplementation>(
    catalogs: [
      testCatalog(components: [_Probe().implementation], version: version),
    ],
    defaultVersion: version,
  );
  addTearDown(processor.dispose);
  try {
    processor.processMessages(<Object?>[
      {
        'version': version.jsonValue,
        'createSurface': {'surfaceId': surfaceId, 'catalogId': catalogId},
      },
      {
        'version': version.jsonValue,
        'updateComponents': {
          'surfaceId': surfaceId,
          'components': [
            {'id': 'root', 'component': 'Probe', ...properties},
          ],
        },
      },
    ]);
  } on A2uiError catch (error) {
    return error;
  }
  return null;
}

void main() {
  testWidgets('each shape reaches the builder as what generated code reads', (
    tester,
  ) async {
    final A2uiProtocolVersion version = protocolVersions.currentValue!;
    final probe = _Probe();
    final surface = await TestSurface.pump(
      tester,
      testCatalog(components: [probe.implementation], version: version),
      [
        {
          'id': 'root',
          'component': 'Probe',
          'text': bound('/text', version),
          'size': 'large',
          'count': bound('/count', version),
          'on': true,
          'tags': ['a', 'b'],
          'values': bound('/values', version),
          'item': bound('/item', version),
          'child': 'single',
          'ids': ['first', 'second'],
          'rows': {'componentId': 'row', 'path': '/rows'},
          'onTap': {
            'event': {'name': 'tapped'},
          },
          'checks': [
            {
              'condition': calling('required', {
                'value': bound('/text', version),
              }, version),
              'message': 'Say something.',
            },
          ],
        },
        _text('single', 'Single'),
        _text('first', 'First'),
        _text('second', 'Second'),
        _text('row', bound('name', version)),
      ],
      initialData: {
        'text': 'Hello',
        'count': 3,
        'values': [1, 2.5],
        'item': {'label': 'Milk'},
        'rows': [
          {'name': 'Row one'},
          {'name': 'Row two'},
        ],
      },
    );
    final ComponentProps props = probe.props!;

    // Dynamic values arrive as bindings, writable when bound to a path.
    expect(props['text'], isA<WritableBinding<Object?>>());
    expect(props.string('text'), 'Hello');
    expect(props['size'], isA<ResolvedBinding<Object?>>());
    expect(props.string('size'), 'large');
    expect(props.number('count'), 3);
    expect(props.boolean('on'), isTrue);
    expect(props.value('tags'), ['a', 'b']);
    expect(props.value('values'), [1, 2.5]);
    expect(props.value('item'), {'label': 'Milk'});
    expect(props.writable('item'), isNotNull);

    // Children arrive as nodes, a template expanded over its path.
    expect(props.child('child'), isNotNull);
    expect(props.children('ids'), hasLength(2));
    expect(props.children('rows'), hasLength(2));
    for (final text in ['Single', 'First', 'Second', 'Row one', 'Row two']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }

    // An action arrives as a closure that dispatches it.
    await props.action('onTap')!();
    expect([for (final a in surface.actions) a.name], ['tapped']);

    // The checks arrive evaluated.
    expect(props.isValid, isTrue);
    await surface.send([data('', path: '/text')]);
    expect(probe.props!.isValid, isFalse);
    expect(probe.props!.validationErrors, ['Say something.']);
  }, variant: protocolVersions);

  testWidgets('every value can be bound to a path', (tester) async {
    final A2uiProtocolVersion version = protocolVersions.currentValue!;
    final probe = _Probe();
    await TestSurface.pump(
      tester,
      testCatalog(components: [probe.implementation], version: version),
      [
        {
          'id': 'root',
          'component': 'Probe',
          for (final String name in _values.keys)
            name: bound('/$name', version),
        },
      ],
      initialData: _values,
    );

    for (final MapEntry(key: name, :value) in _values.entries) {
      expect(probe.props!.value(name), value, reason: name);
      expect(probe.props!.writable(name)?.path, '/$name', reason: name);
    }
  }, variant: protocolVersions);

  testWidgets('a value can be computed, and so can what an action runs', (
    tester,
  ) async {
    final A2uiProtocolVersion version = protocolVersions.currentValue!;
    final probe = _Probe();
    final ran = <Object?>[];
    await TestSurface.pump(
      tester,
      testCatalog(
        components: [probe.implementation],
        functions: [
          GenUiClientFunction(
            name: 'note',
            description: 'Keeps what it is given, and gives it back.',
            argumentSchema: S.object(
              properties: {'value': GenUiSchemas.string()},
              required: ['value'],
            ),
            returnType: A2uiReturnType.string,
            body: (args, context) {
              ran.add(args['value']);
              return args['value'];
            },
          ),
        ],
        version: version,
      ),
      [
        {
          'id': 'root',
          'component': 'Probe',
          for (final name in ['text', 'size'])
            name: calling('note', {'value': bound('/$name', version)}, version),
          'onTap': {
            'functionCall': calling('note', {'value': 'tapped'}, version),
          },
        },
      ],
      initialData: _values,
    );

    expect(probe.props!.string('text'), 'Hello');
    expect(probe.props!.string('size'), 'large');
    await probe.props!.action('onTap')!();
    expect(ran.last, 'tapped');
  }, variant: protocolVersions);

  // Taken for a plain object, a binding in the other version's spelling would
  // draw as if the agent had sent nothing. Turned away, the agent hears of it.
  for (final (A2uiProtocolVersion version, A2uiProtocolVersion other) in [
    (A2uiProtocolVersion.v0_9, A2uiProtocolVersion.v1_0),
    (A2uiProtocolVersion.v1_0, A2uiProtocolVersion.v0_9),
  ]) {
    test('v${version.semverValue} turns away the spelling of '
        'v${other.semverValue}', () {
      for (final String name in _values.keys) {
        expect(
          _rejection(version, {name: bound('/$name', other)}),
          isA<A2uiValidationError>(),
          reason: '$name bound to a path',
        );
        expect(
          _rejection(version, {name: calling('formatString', {}, other)}),
          isA<A2uiValidationError>(),
          reason: '$name computed',
        );
      }
    });

    test('v${version.semverValue} takes a call to a function the catalog '
        'lacks', () {
      // a2ui_core reports it when it runs, and draws the rest of the surface.
      expect(
        _rejection(version, {'text': calling('nobodyHasThis', {}, version)}),
        isNull,
      );
    });
  }

  test('a description replaces the shared one and keeps the marker', () {
    final Map<String, Object?> value = GenUiSchemas.string(
      description: 'The title.',
    ).value;
    expect(value['description'], 'The title.');
    expect(value['commonTypesRef'], endsWith('/DynamicString'));
    expect(
      CommonSchemas.dynamicString.value['description'],
      isNot('The title.'),
    );
  });

  test('a component takes the properties every basic component takes', () {
    final Map<String, Object?> value = GenUiSchemas.component(
      description: 'A card.',
      properties: {'title': GenUiSchemas.string()},
      required: ['title'],
    ).value;
    final properties = value['properties']! as Map<String, Object?>;
    expect(properties.keys, ['title', 'accessibility', 'weight']);
    expect(value['required'], ['title']);
    expect(value['additionalProperties'], isFalse);
  });
}
