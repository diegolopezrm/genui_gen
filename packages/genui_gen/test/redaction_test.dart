import 'package:a2ui_core/a2ui_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui_gen/genui_gen.dart';
import 'package:genui_gen/tracing.dart';

import 'support/surface.dart';

typedef JsonMap = Map<String, Object?>;

/// A function that fails, and says with what.
final GenUiClientFunction _refuses = GenUiClientFunction(
  name: 'refuses',
  description: 'Fails, quoting its argument.',
  argumentSchema: S.object(properties: {'value': GenUiSchemas.string()}),
  returnType: A2uiReturnType.string,
  body: (args, context) =>
      throw FormatException('Banana is not "${args['value']}"'),
);

/// What a recording of [surface] holds of the actions and errors it sends from
/// here on.
List<JsonMap> Function() _record(TestSurface surface, List<String> redact) {
  final recorder = GenUiTraceRecorder.attach(surface.processor, redact: redact);
  addTearDown(recorder.dispose);
  return () => [
    for (final GenUiTraceStep step in recorder.build().steps)
      if (step is GenUiEventStep) step.event! as JsonMap,
  ];
}

void main() {
  A2uiProtocolVersion version() => protocolVersions.currentValue!;
  JsonMap path(String path) => bound(path, version());
  JsonMap call(String function, JsonMap args) =>
      calling(function, args, version());

  /// A surface whose root is a button that sends [event].
  Future<TestSurface> button(
    WidgetTester tester,
    JsonMap event, {
    JsonMap root = const {
      'component': 'Column',
      'children': ['send'],
    },
    required JsonMap data,
  }) => TestSurface.pump(tester, testCatalog(version: version()), [
    {'id': 'root', ...root},
    {
      'id': 'send',
      'component': 'Button',
      'child': 'label',
      'action': {
        'event': {'name': 'save', ...event},
      },
    },
    {'id': 'label', 'component': 'Text', 'text': 'Send'},
  ], initialData: data);

  Future<void> send(WidgetTester tester) async {
    await tester.tap(find.text('Send').first);
    await tester.pumpAndSettle();
  }

  group('redact, in an action', () {
    testWidgets('blanks what the button reads from the path', (tester) async {
      final TestSurface surface = await button(
        tester,
        {
          'context': {
            'email': path('/user/email'),
            'user': path('/user'),
            'greeting': call('formatString', {'value': r'Hi ${/user/email}'}),
            'born': call('formatDate', {
              'value': path('/user/born'),
              'format': 'dd MMM yyyy',
            }),
            'adult': path('/user/adult'),
            'nick': path('/user/nick'),
            'hello': call('formatString', {'value': r'Hi ${/user/nick}'}),
            'plan': 'pro',
          },
        },
        data: {
          'user': {
            'email': 'ada@example.com',
            'born': '1990-05-01',
            'adult': true,
            'nick': 'ada',
          },
        },
      );
      final List<JsonMap> Function() events = _record(surface, const [
        '/user/email',
        '/user/born',
        '/user/adult',
      ]);

      await send(tester);

      final action = events().single['action']! as JsonMap;
      expect(action['name'], 'save');
      expect(action['sourceComponentId'], 'send');
      expect(action['context'], {
        'email': '[redacted]',
        'user': '[redacted]',
        'greeting': '[redacted]',
        // A date that no longer reads as the data has it.
        'born': '[redacted]',
        'adult': '[redacted]',
        'nick': 'ada',
        'hello': 'Hi ada',
        'plan': 'pro',
      });
      // Only the recording: the app gets what was sent.
      expect(surface.actions.single.context, {
        'email': 'ada@example.com',
        'user': surface.read('/user'),
        'greeting': 'Hi ada@example.com',
        'born': '01 May 1990',
        'adult': true,
        'nick': 'ada',
        'hello': 'Hi ada',
        'plan': 'pro',
      });
    }, variant: protocolVersions);

    testWidgets('blanks what a row of a template reads', (tester) async {
      final TestSurface surface = await button(
        tester,
        {
          'context': {'email': path('email'), 'id': path('id')},
        },
        root: {
          'component': 'Column',
          'children': {'componentId': 'send', 'path': '/people'},
        },
        data: {
          'people': [
            {'id': 'p1', 'email': 'ada@example.com'},
          ],
        },
      );
      final List<JsonMap> Function() events = _record(surface, const [
        '/people/0/email',
      ]);

      await send(tester);

      expect((events().single['action']! as JsonMap)['context'], {
        'email': '[redacted]',
        'id': 'p1',
      });
    }, variant: protocolVersions);

    testWidgets('blanks a v1.0 userMessage that reads it', (tester) async {
      final TestSurface surface = await TestSurface.pump(
        tester,
        testCatalog(version: A2uiProtocolVersion.v1_0),
        [
          for (final (String id, String field) in [
            ('root', 'email'),
            ('other', 'nick'),
          ])
            {
              'id': id,
              'component': 'Button',
              'child': '${id}_label',
              'action': {
                'event': {
                  'name': id,
                  'userMessage': {
                    '@call': 'formatString',
                    'args': {'value': 'I am \${/user/$field}'},
                  },
                },
              },
            },
          {'id': 'root_label', 'component': 'Text', 'text': 'Send'},
          {'id': 'other_label', 'component': 'Text', 'text': 'Other'},
        ],
        initialData: {
          'user': {'email': 'ada@example.com', 'nick': 'ada'},
        },
      );
      final List<JsonMap> Function() events = _record(surface, const [
        '/user/email',
      ]);

      await send(tester);

      expect(
        (events().single['action']! as JsonMap)['userMessage'],
        '[redacted]',
      );
      expect(surface.actions.single.userMessage, 'I am ada@example.com');
    });

    testWidgets('blanks the value in what a component sends by hand', (
      tester,
    ) async {
      final TestSurface surface = await button(
        tester,
        const {},
        data: {
          'user': {'email': 'ada@example.com', 'age': 36},
        },
      );
      final List<JsonMap> Function() events = _record(surface, const ['/user']);

      await surface.model.dispatchAction({
        'name': 'rate',
        'context': {
          'stars': 5,
          'age': 36,
          'by': ['ada@example.com'],
          'note': 'From ada@example.com, 36 years old.',
        },
      }, 'send');

      expect((events().single['action']! as JsonMap)['context'], {
        'stars': 5,
        'age': '[redacted]',
        'by': ['[redacted]'],
        'note': 'From [redacted], [redacted] years old.',
      });
    }, variant: protocolVersions);

    testWidgets('keeps only the names once the surface is gone', (
      tester,
    ) async {
      final TestSurface surface = await button(
        tester,
        {
          'context': {'email': path('/user/email')},
        },
        data: {
          'user': {'email': 'ada@example.com'},
        },
      );
      // An app that was listening first, and closes the surface right there.
      surface.processor.model.onAction.subscribe(
        (_) => surface.processor.model.deleteSurface(surfaceId),
      );
      final List<JsonMap> Function() events = _record(surface, const [
        '/user/email',
      ]);

      await send(tester);

      final action = events().single['action']! as JsonMap;
      expect(action['name'], 'save');
      expect(action['context'], '[redacted]');
    }, variant: protocolVersions);
  });

  group('redact, in an error', () {
    Future<Object?> messageFor(WidgetTester tester, String value) async {
      final TestSurface surface = await TestSurface.pump(
        tester,
        testCatalog(functions: [_refuses], version: version()),
        [
          {'id': 'root', 'component': 'Text', 'text': 'Nothing yet'},
        ],
        initialData: {
          'user': {'email': value},
        },
      );
      final List<JsonMap> Function() events = _record(surface, const ['/user']);
      await surface.send([
        components([
          {
            'id': 'root',
            'component': 'Text',
            'text': call('refuses', {'value': path('/user/email')}),
          },
        ]),
      ]);
      await tester.pumpAndSettle();
      return (events().first['error']! as JsonMap)['message'];
    }

    testWidgets('blanks the value and keeps the rest', (tester) async {
      expect(
        await messageFor(tester, 'ada@example.com'),
        allOf(contains('Banana is not "[redacted]"'), isNot(contains('ada@'))),
      );
    }, variant: protocolVersions);

    testWidgets('blanks a value the data no longer has', (tester) async {
      final TestSurface surface = await TestSurface.pump(
        tester,
        testCatalog(version: version()),
        [
          {'id': 'root', 'component': 'Text', 'text': 'Sign up'},
        ],
        initialData: {'email': 'ada@example.com'},
      );
      final List<JsonMap> Function() events = _record(surface, const [
        '/email',
      ]);

      // The form is cleared on sending it, and then the server answers.
      surface.model.dataModel.set('/email', '');
      await surface.model.dispatchError(
        A2uiRendererError(
          code: 'TAKEN',
          surfaceId: surfaceId,
          message: 'ada@example.com already has an account.',
        ),
      );
      await tester.pump();

      expect(
        (events().single['error']! as JsonMap)['message'],
        '[redacted] already has an account.',
      );
    }, variant: protocolVersions);

    testWidgets('leaves alone the words a short value is part of', (
      tester,
    ) async {
      expect(
        await messageFor(tester, 'ana'),
        contains('Banana is not "[redacted]"'),
      );
    }, variant: protocolVersions);
  });
}
