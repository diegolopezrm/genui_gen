import 'package:flutter_test/flutter_test.dart';
import 'package:genui_gen/genui_gen.dart';
import 'package:genui_gen/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'support/surface.dart';

/// A component that casts what the agent sent, which is what the fuzzer is
/// for: fine with its own example, and fatal on a binding that resolves to
/// nothing, which its schema allows.
final GenUiComponent fragile = GenUiComponent(
  name: 'Fragile',
  schema: GenUiSchemas.component(
    description: 'Casts its property instead of coercing it.',
    properties: {'label': GenUiSchemas.string()},
    required: ['label'],
  ),
  examples: ['[{"id": "root", "component": "Fragile", "label": "hello"}]'],
  builder: (context, node, props, buildChild) => _Fragile(props.value('label')),
);

/// The cast happens while the widget builds, which is where a real one
/// happens.
class _Fragile extends StatelessWidget {
  const _Fragile(this.raw);

  final Object? raw;

  @override
  Widget build(BuildContext context) => Text(raw! as String);
}

final Schema sturdySchema = GenUiSchemas.component(
  description: 'Coerces its property.',
  properties: {'label': GenUiSchemas.string()},
  required: ['label'],
);

/// The same component, written the way the generator writes one.
final GenUiComponent sturdy = GenUiComponent(
  name: 'Sturdy',
  schema: sturdySchema,
  examples: ['[{"id": "root", "component": "Sturdy", "label": "hello"}]'],
  builder: (context, node, props, buildChild) =>
      Text(props.string('label') ?? 'missing'),
);

CatalogImplementation catalogOf(List<ComponentImplementation> components) =>
    CatalogImplementation(id: 'test.fuzz', components: components);

void main() {
  testWidgets('a component that casts is reported, with the case to paste', (
    tester,
  ) async {
    final findings = await genUiFuzz(
      catalog: catalogOf([fragile]),
      pump: tester.pumpWidget,
    );

    expect(findings, isNotEmpty);
    expect(findings.every((f) => f.component == 'Fragile'), isTrue);
    expect(
      findings.any((f) => f.kind == GenUiFuzzKind.threw),
      isTrue,
      reason: 'a cast on a property the schema lets the model fill',
    );
    // The finding carries the exact component, not a description of it.
    final threw = findings.firstWhere((f) => f.kind == GenUiFuzzKind.threw);
    expect(threw.componentJson, contains('"component":"Fragile"'));
    expect(threw.mutation, isNotEmpty);
  });

  testWidgets('a component that coerces is left alone', (tester) async {
    final findings = await genUiFuzz(
      catalog: catalogOf([sturdy]),
      pump: tester.pumpWidget,
    );
    expect(findings, isEmpty, reason: findings.join('\n'));
  });

  testWidgets('a binding and a call reach the widget on either version', (
    tester,
  ) async {
    // Spelled for the other version, the schema would turn them away and the
    // cases would be skipped without a word.
    final findings = await genUiFuzz(
      catalog: testCatalog(
        components: [fragile],
        version: protocolVersions.currentValue!,
      ),
      pump: tester.pumpWidget,
    );
    expect(
      findings.map((f) => f.mutation),
      containsAll([
        '`label` as an unresolved binding',
        '`label` as a call to a function nobody registered',
      ]),
    );
  }, variant: protocolVersions);

  testWidgets('an example with a binding is drawn on either version', (
    tester,
  ) async {
    final bindable = GenUiComponent(
      name: 'Bindable',
      schema: sturdySchema,
      examples: [
        '[{"id": "root", "component": "Bindable", "label": {"path": "/label"}}]',
      ],
      builder: sturdy.builder,
    );
    final findings = await genUiFuzz(
      catalog: testCatalog(
        components: [bindable],
        version: protocolVersions.currentValue!,
      ),
      pump: tester.pumpWidget,
    );
    expect(findings, isEmpty, reason: findings.join('\n'));
  }, variant: protocolVersions);

  testWidgets('skip and only decide what runs', (tester) async {
    final both = catalogOf([fragile, sturdy]);

    final skipped = await genUiFuzz(
      catalog: both,
      pump: tester.pumpWidget,
      skip: {'Fragile'},
    );
    expect(skipped, isEmpty);

    final onlyFragile = await genUiFuzz(
      catalog: both,
      pump: tester.pumpWidget,
      only: {'Fragile'},
    );
    expect(onlyFragile, isNotEmpty);
    expect(onlyFragile.every((f) => f.component == 'Fragile'), isTrue);
  });

  testWidgets('the case count per component is bounded and reproducible', (
    tester,
  ) async {
    final first = await genUiFuzz(
      catalog: catalogOf([fragile]),
      pump: tester.pumpWidget,
      maxCasesPerComponent: 3,
    );
    final second = await genUiFuzz(
      catalog: catalogOf([fragile]),
      pump: tester.pumpWidget,
      maxCasesPerComponent: 3,
    );

    expect(first.length, lessThanOrEqualTo(3));
    expect(
      first.map((f) => f.mutation).toList(),
      second.map((f) => f.mutation).toList(),
      reason: 'the same bound has to drop the same tail',
    );
  });

  testWidgets('an empty render is only reported when asked for', (
    tester,
  ) async {
    final off = await genUiFuzz(
      catalog: catalogOf([sturdy]),
      pump: tester.pumpWidget,
    );
    final on = await genUiFuzz(
      catalog: catalogOf([sturdy]),
      pump: tester.pumpWidget,
      reportEmpty: true,
    );
    expect(off.where((f) => f.kind == GenUiFuzzKind.renderedNothing), isEmpty);
    expect(on.length, greaterThanOrEqualTo(off.length));
  });

  testWidgets('a case the schema turns away is not a finding', (tester) async {
    final findings = await genUiFuzz(
      catalog: catalogOf([fragile]),
      pump: tester.pumpWidget,
    );
    // A number is not a string, so the message never reaches the widget:
    // the agent gets an error back instead.
    expect(
      findings.map((f) => f.mutation),
      isNot(contains('`label` as a number')),
    );
  });

  testWidgets('an example the schema rejects is reported as such', (
    tester,
  ) async {
    final drifted = GenUiComponent(
      name: 'Drifted',
      schema: GenUiSchemas.component(
        description: 'Its example lost a required property.',
        properties: {'label': GenUiSchemas.string()},
        required: ['label'],
      ),
      examples: ['[{"id": "root", "component": "Drifted"}]'],
      builder: (context, node, props, buildChild) => const SizedBox(),
    );
    final findings = await genUiFuzz(
      catalog: catalogOf([drifted]),
      pump: tester.pumpWidget,
    );
    expect(findings, hasLength(1));
    expect(findings.single.kind, GenUiFuzzKind.rejected);
    expect(genUiFuzzSummary(findings), contains('its example was rejected'));
  });

  test('the summary groups by component', () {
    const finding = GenUiFuzzFinding(
      component: 'Fragile',
      mutation: '`label` as a number',
      kind: GenUiFuzzKind.threw,
      detail: 'not a subtype',
      componentJson: '{}',
    );
    expect(genUiFuzzSummary(const []), 'nothing broke');
    final summary = genUiFuzzSummary(const [finding, finding]);
    expect(summary, contains('2 in 1 component'));
    expect(summary, contains('Fragile'));
  });

  group('the app it is drawn in', () {
    testWidgets('a component that needs its app is fuzzed inside it', (
      tester,
    ) async {
      final catalog = catalogOf([branded]);

      // Without the app's theme, the component fails on the missing
      // extension before any case gets a chance to.
      final List<GenUiFuzzFinding> bare = await genUiFuzz(
        catalog: catalog,
        pump: tester.pumpWidget,
      );
      expect(bare, hasLength(1));
      expect(bare.single.mutation, 'its own generated example');

      // Inside it, the component is held to what its schema allows, and it
      // coerces, so nothing breaks.
      final List<GenUiFuzzFinding> hosted = await genUiFuzz(
        catalog: catalog,
        pump: tester.pumpWidget,
        host: (surface) => MaterialApp(
          theme: ThemeData(extensions: const [_Brand(Color(0xFF0B7552))]),
          home: Scaffold(body: SingleChildScrollView(child: surface)),
        ),
      );
      expect(hosted, isEmpty, reason: genUiFuzzSummary(hosted));
    });
  });
}

/// A colour the app's theme carries, the way a design system's tokens do.
class _Brand extends ThemeExtension<_Brand> {
  const _Brand(this.color);

  final Color color;

  @override
  _Brand copyWith() => this;

  @override
  _Brand lerp(_Brand? other, double t) => this;
}

/// A sturdy component that reads its app's theme extension, and only works
/// inside an app that has it.
final GenUiComponent branded = GenUiComponent(
  name: 'Branded',
  schema: GenUiSchemas.component(
    description: 'A label on the brand colour.',
    properties: {'label': GenUiSchemas.string()},
    required: ['label'],
  ),
  examples: ['[{"id": "root", "component": "Branded", "label": "hello"}]'],
  builder: (context, node, props, buildChild) => ColoredBox(
    color: Theme.of(context).extension<_Brand>()!.color,
    child: Text(props.string('label') ?? ''),
  ),
);
