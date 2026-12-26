import 'dart:convert';

import 'package:a2ui_core/a2ui_core.dart' show A2uiProtocolVersion;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui_gen/genui_gen.dart';

GenUiComponent _component(String name, List<String> examples) => GenUiComponent(
  name: name,
  schema: GenUiSchemas.component(description: 'A $name.'),
  examples: examples,
  builder: (context, node, props, buildChild) => const SizedBox(),
);

void main() {
  group('genUiExampleInstructions', () {
    test('shows each example as compact JSON under its component', () {
      final String instructions = genUiExampleInstructions([
        _component('Card', ['[\n  {"id": "root", "component": "Card"}\n]']),
      ])!;

      expect(instructions, contains('`updateComponents`'));
      expect(instructions, contains('### Card'));
      expect(
        instructions,
        contains('```json\n[{"id":"root","component":"Card"}]\n```'),
      );
    });

    test('leaves out a component without examples', () {
      final GenUiComponent card = _component('Card', [
        jsonEncode([
          {'id': 'root', 'component': 'Card'},
        ]),
      ]);
      final ComponentImplementation plain = ComponentImplementation(
        name: 'Plain',
        schema: GenUiSchemas.component(description: 'Hand-written.'),
        builder: (context, node, props, buildChild) => const SizedBox(),
      );

      final String instructions = genUiExampleInstructions([
        plain,
        _component('Bare', const []),
        card,
      ])!;
      expect(instructions, isNot(contains('Plain')));
      expect(instructions, isNot(contains('Bare')));
      expect(instructions, contains('### Card'));
    });

    group('spells the examples the way the catalog\'s version does', () {
      /// What an agent reads of an example with [root] and a list below it.
      List<Object?> shown(
        Map<String, Object?> root,
        A2uiProtocolVersion? version,
      ) {
        final String instructions = genUiExampleInstructions([
          _component('Row', [
            jsonEncode([
              {'id': 'root', 'component': 'Row', ...root},
              {
                'id': 'list',
                'component': 'Column',
                'children': {'componentId': 'entry', 'path': '/entries'},
              },
            ]),
          ]),
        ], protocolVersion: version)!;
        final String json = instructions.split('```json\n').last;
        return jsonDecode(json.split('\n```').first) as List<Object?>;
      }

      const written = {
        'value': {'path': '/value'},
        'total': {
          'call': 'formatPrice',
          'args': {
            'cents': {'path': '/cents'},
            // An argument that happens to be called `path`.
            'path': '/not/a/binding',
          },
          'returnType': 'string',
        },
      };
      const template = {
        'id': 'list',
        'component': 'Column',
        'children': {'componentId': 'entry', 'path': '/entries'},
      };

      test('as they are written for v0.9, and for no version', () {
        for (final A2uiProtocolVersion? version in [
          A2uiProtocolVersion.v0_9,
          null,
        ]) {
          expect(shown(written, version), [
            {'id': 'root', 'component': 'Row', ...written},
            template,
          ]);
        }
      });

      test('with an @ for v1.0, except the path of a template', () {
        expect(shown(written, A2uiProtocolVersion.v1_0), [
          {
            'id': 'root',
            'component': 'Row',
            'value': {'@path': '/value'},
            'total': {
              '@call': 'formatPrice',
              'args': {
                'cents': {'@path': '/cents'},
                'path': '/not/a/binding',
              },
            },
          },
          template,
        ]);
      });
    });

    test('is null when there is nothing to show', () {
      expect(genUiExampleInstructions(const []), isNull);
      expect(genUiExampleInstructions([_component('Bare', const [])]), isNull);
    });

    test('travels in the catalog document', () {
      final CatalogImplementation catalog = CatalogImplementation(
        id: 'dev.dlsoft.test',
        components: [
          _component('Card', ['[{"id": "root", "component": "Card"}]']),
        ],
        instructions: genUiExampleInstructions([
          _component('Card', ['[{"id": "root", "component": "Card"}]']),
        ]),
      );

      expect(
        genUiCatalogJson(catalog)['instructions'],
        contains('"component":"Card"'),
      );
    });
  });
}
