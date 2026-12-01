import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';

class _FakeClaudeCliSession implements ClaudeCliProcessSession {
  _FakeClaudeCliSession({
    required this.stdout,
    required this.exitCode,
    this.onKill,
  });

  @override
  final Stream<List<int>> stdout;
  @override
  Stream<List<int>> get stderr => const Stream<List<int>>.empty();
  @override
  final Future<int> exitCode;
  final Future<void> Function()? onKill;

  @override
  Future<void> kill() async {
    await onKill?.call();
  }
}

class _FakeClaudeCliProcessRunner implements ClaudeCliProcessRunner {
  _FakeClaudeCliProcessRunner({
    required this.onRun,
    required this.onStart,
  });

  final Future<ClaudeCliCommandResult> Function(
    String executable,
    List<String> arguments,
  )
  onRun;

  final Future<ClaudeCliProcessSession> Function(
    String executable,
    List<String> arguments,
    String stdinText,
  )
  onStart;

  @override
  Future<ClaudeCliCommandResult> run(
    String executable,
    List<String> arguments, {
    Duration timeout = const Duration(seconds: 5),
  }) => onRun(executable, arguments);

  @override
  Future<ClaudeCliProcessSession> start(
    String executable,
    List<String> arguments, {
    required String stdinText,
  }) => onStart(executable, arguments, stdinText);
}

void main() {
  group('ClaudeCliClient', () {
    test('detectAvailability vérifie claude --version', () async {
      final runner = _FakeClaudeCliProcessRunner(
        onRun: (exe, args) async {
          expect(exe, 'claude');
          expect(args, ['--version']);
          return const ClaudeCliCommandResult(
            exitCode: 0,
            stdout: '2.1.0 (Claude Code)',
            stderr: '',
          );
        },
        onStart: (_, _, _) => throw UnimplementedError(),
      );

      final client = ClaudeCliClient(processRunner: runner);
      final availability = await client.detectAvailability();
      expect(availability.isAvailable, isTrue);
      expect(availability.version, '2.1.0 (Claude Code)');
    });

    test(
      'streame les événements NDJSON de claude -p via stdin et désactive les outils locaux (--tools "")',
      () async {
        late String capturedStdin;
        late List<String> capturedArgs;

        final runner = _FakeClaudeCliProcessRunner(
          onRun: (_, _) => throw UnimplementedError(),
          onStart: (exe, args, stdinText) async {
            capturedArgs = args;
            capturedStdin = stdinText;
            final ndjsonLines = <String>[
              jsonEncode({
                'type': 'stream_event',
                'event': {
                  'type': 'content_block_delta',
                  'delta': {'type': 'text_delta', 'text': '{"message":"Cli '},
                },
              }),
              jsonEncode({
                'type': 'stream_event',
                'event': {
                  'type': 'content_block_delta',
                  'delta': {'type': 'text_delta', 'text': 'OK"}'},
                },
              }),
              jsonEncode({
                'type': 'result',
                'is_error': false,
                'result': '{"message":"Cli OK"}',
              }),
            ];
            return _FakeClaudeCliSession(
              stdout: Stream<List<int>>.fromIterable([
                for (final l in ndjsonLines) utf8.encode('$l\n'),
              ]),
              exitCode: Future<int>.value(0),
            );
          },
        );

        final client = ClaudeCliClient(processRunner: runner);
        final events = await client
            .streamGenerate(
              'Génère une vision',
              systemInstruction: 'Agent Vision',
              staticGuide: 'Guide statique',
              speedMode: VibeAiSpeedMode.ultraFast,
            )
            .toList();

        expect(capturedArgs, containsAllInOrder(['-p', '--output-format', 'stream-json']));
        expect(capturedArgs, containsAllInOrder(['--tools', '']));
        expect(capturedArgs, containsAllInOrder(['--model', 'claude-haiku-4-5']));
        expect(capturedStdin, contains('Agent Vision'));
        expect(capturedStdin, contains('Guide statique'));
        expect(capturedStdin, contains('Génère une vision'));
        expect(events, hasLength(3));
        expect(events.last.isDone, isTrue);
        expect(events.last.accumulatedText, '{"message":"Cli OK"}');
      },
    );

    test(
      'tue le sous-processus claude lors de l\'annulation via VibeCancellationToken',
      () async {
        final stdoutController = StreamController<List<int>>();
        var killed = false;

        final runner = _FakeClaudeCliProcessRunner(
          onRun: (_, _) => throw UnimplementedError(),
          onStart: (_, _, _) async => _FakeClaudeCliSession(
            stdout: stdoutController.stream,
            exitCode: Completer<int>().future,
            onKill: () async {
              killed = true;
            },
          ),
        );

        final client = ClaudeCliClient(processRunner: runner);
        final token = VibeCancellationToken();

        Object? error;
        final done = Completer<void>();
        client
            .streamGenerate('Test annulation', cancellationToken: token)
            .listen(
              (_) {},
              onError: (Object e) {
                error = e;
              },
              onDone: () {
                if (!done.isCompleted) done.complete();
              },
            );

        await Future<void>.delayed(Duration.zero);
        token.cancel();
        await done.future.timeout(const Duration(seconds: 1));

        expect(killed, isTrue);
        expect(error, isA<VibeCancelledException>());
        await stdoutController.close();
      },
    );
  });
}
