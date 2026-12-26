import 'dart:async';
import 'dart:convert';

import 'package:at_repl/constants.dart';
import 'package:at_repl/exit_codes.dart';
import 'package:at_repl/single_command_runner.dart';
import 'package:test/test.dart';

import 'fake_backend.dart';

void main() {
  late FakeBackend backend;
  late StringBuffer out;
  late StringBuffer err;

  SingleCommandRunner runner({
    bool json = false,
    Duration? monitorTimeout,
    int? monitorCount,
    Future<void>? stopSignal,
  }) {
    return SingleCommandRunner(
      backend,
      out: out,
      err: err,
      json: json,
      monitorTimeout: monitorTimeout,
      monitorCount: monitorCount,
      stopSignal: stopSignal,
    );
  }

  List<Map<String, dynamic>> jsonLines(StringBuffer buffer) {
    return const LineSplitter()
        .convert(buffer.toString())
        .map((String line) => jsonDecode(line) as Map<String, dynamic>)
        .toList();
  }

  setUp(() {
    backend = FakeBackend();
    out = StringBuffer();
    err = StringBuffer();
  });

  group('records', () {
    test('put, get, scan and delete print plain results', () async {
      final int code = await runner().runAll(<String>[
        '/put @bob:note.demo@alice hello  world',
        '/get @bob:note.demo@alice',
        '/scan demo',
        '/delete @bob:note.demo@alice',
      ]);

      expect(code, ExitCodes.success);
      expect(
          out.toString(),
          '@bob:note.demo@alice\n'
          'hello  world\n'
          '@bob:note.demo@alice\n'
          '@bob:note.demo@alice\n');
      expect(err.toString(), isEmpty);
      expect(backend.records, isEmpty);
    });

    test('get of a missing key fails with exit code 1 on stderr', () async {
      final int code = await runner().run('/get missing.demo@alice');

      expect(code, ExitCodes.commandFailed);
      expect(out.toString(), isEmpty);
      expect(err.toString(), contains('AtKeyNotFoundException'));
    });

    test('put that the server rejects fails', () async {
      backend.putResult = false;

      final int code = await runner().run('/put note.demo@alice v');

      expect(code, ExitCodes.commandFailed);
      expect(err.toString(), contains('did not store'));
    });

    test('delete of a missing key fails', () async {
      final int code = await runner().run('/delete missing.demo@alice');

      expect(code, ExitCodes.commandFailed);
    });

    test('scan without regex lists every key', () async {
      backend.records['a.demo@alice'] = '1';
      backend.records['b.other@alice'] = '2';

      await runner().run('/scan');

      expect(out.toString(), 'a.demo@alice\nb.other@alice\n');
    });

    test('inspect hides key-pair records by default', () async {
      backend.records['public:publickey@alice'] = 'k';
      backend.records['@bob:shared_key@alice'] = 'k';
      backend.records['note.demo@alice'] = 'v';

      await runner().run('/inspect');

      expect(out.toString(), 'note.demo@alice\n');
    });

    test('inspect with a regex uses that regex', () async {
      backend.records['public:publickey@alice'] = 'k';
      backend.records['note.demo@alice'] = 'v';

      await runner().run('/inspect publickey');

      expect(out.toString(), 'public:publickey@alice\n');
    });
  });

  group('usage errors', () {
    final Map<String, String> cases = <String, String>{
      '': 'Empty command',
      '/bogus': 'Unknown command',
      '/scanx': 'Unknown command',
      '/get': 'Usage: /get <atKey>',
      '/get a@alice b@alice': 'Usage: /get <atKey>',
      '/put note.demo@alice': 'Usage: /put <atKey> <value>',
      '/delete': 'Usage: /delete <atKey>',
      '/notify @bob:x@alice': 'Usage: /notify <atKey> <value>',
      '/scan [': 'Invalid regex',
      '/monitor (': 'Invalid regex',
      'monitor': 'raw monitor verb',
      'monitor:selfNotifications': 'raw monitor verb',
    };

    for (final MapEntry<String, String> entry in cases.entries) {
      test('"${entry.key}" exits 64', () async {
        final int code = await runner().run(entry.key);

        expect(code, ExitCodes.usage);
        expect(err.toString(), contains(entry.value));
        expect(out.toString(), isEmpty);
      });
    }
  });

  group('runAll', () {
    test('stops at the first failure', () async {
      final int code = await runner().runAll(<String>[
        '/put a.demo@alice 1',
        '/get missing.demo@alice',
        '/put b.demo@alice 2',
      ]);

      expect(code, ExitCodes.commandFailed);
      expect(backend.records.keys, <String>['a.demo@alice']);
    });

    test('a stop signal interrupts a slow command and skips the rest',
        () async {
      final Completer<void> stop = Completer<void>();
      backend.scanGate = Completer<void>();
      final Future<int> result = runner(stopSignal: stop.future)
          .runAll(<String>['/scan', '/put a.demo@alice 1']);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      stop.complete();

      expect(await result, ExitCodes.interrupted);
      expect(err.toString(), 'Error: Interrupted.\n');
      backend.scanGate!.complete();
      await Future<void>.delayed(Duration.zero);
      expect(out.toString(), isEmpty);
      expect(backend.records, isEmpty);
    });

    test('an interrupt names the running command, not an earlier one',
        () async {
      final Completer<void> stop = Completer<void>();
      backend.scanGate = Completer<void>();
      final Future<int> result = runner(json: true, stopSignal: stop.future)
          .runAll(<String>['/put a.demo@alice 1', '/scan', '/get x@alice']);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      stop.complete();

      expect(await result, ExitCodes.interrupted);
      final List<Map<String, dynamic>> errors = jsonLines(err);
      expect(errors.single['command'], '/scan');
      expect(errors.single['exitCode'], ExitCodes.interrupted);
    });

    test('a stop signal before a command skips it', () async {
      final SingleCommandRunner stopped =
          runner(stopSignal: Future<void>.value());
      await Future<void>.delayed(Duration.zero);

      final int code = await stopped.runAll(<String>['/put a.demo@alice 1']);

      expect(code, ExitCodes.interrupted);
      expect(backend.records, isEmpty);
    });
  });

  group('raw verbs', () {
    test('strips the data: prefix', () async {
      backend.verbResponses['llookup:note.demo@alice'] = 'data:hello';

      final int code = await runner().run('llookup:note.demo@alice');

      expect(code, ExitCodes.success);
      expect(out.toString(), 'hello\n');
    });

    test('trims JSON payloads and decodes them in JSON mode', () async {
      backend.verbResponses['stats'] = 'data: [{"id":"1"}]';

      await runner().run('stats');
      await runner(json: true).run('stats');

      final List<String> lines = const LineSplitter().convert(out.toString());
      expect(lines.first, '[{"id":"1"}]');
      expect(jsonDecode(lines.last), <String, Object?>{
        'command': 'stats',
        'ok': true,
        'result': <Object?>[
          <String, Object?>{'id': '1'}
        ],
      });
    });

    test('an error: response fails', () async {
      backend.verbResponses['bad'] = 'error:AT0011-invalid';

      final int code = await runner().run('bad');

      expect(code, ExitCodes.commandFailed);
      expect(err.toString(), contains('AT0011'));
    });

    test('an AtException fails with exit code 1', () async {
      final int code = await runner().run('llookup:nothing@alice');

      expect(code, ExitCodes.commandFailed);
      expect(err.toString(), contains('no response for'));
    });
  });

  group('notifications', () {
    test('notify prints the notification id', () async {
      final int code =
          await runner().run('/notify @bob:ping.demo@alice hi there');

      expect(code, ExitCodes.success);
      expect(out.toString(), 'notification-1\n');
      expect(
          backend.notifications.single, ('@bob:ping.demo@alice', 'hi there'));
    });

    test('inspect_notify lists notify:list entries', () async {
      backend.verbResponses['notify:list'] =
          'data:[{"id":"n1","from":"@bob"},{"id":"n2","from":"@carol"}]';

      await runner(json: true).run('/inspect_notify');

      final Map<String, dynamic> line = jsonLines(out).single;
      expect(line['ok'], isTrue);
      expect((line['result'] as List<dynamic>).length, 2);
    });

    test('inspect_notify handles an empty list', () async {
      backend.verbResponses['notify:list'] = 'data:null';

      final int code = await runner().run('/inspect_notify');

      expect(code, ExitCodes.success);
      expect(out.toString(), isEmpty);
    });

    test('monitor stops after --monitor-count notifications', () async {
      final Future<int> result =
          runner(json: true, monitorCount: 2).run('/monitor');
      backend.monitorController
        ..add(<String, Object?>{'id': '1'})
        ..add(<String, Object?>{'id': '2'})
        ..add(<String, Object?>{'id': '3'});

      expect(await result, ExitCodes.success);
      expect(backend.lastMonitorRegex, defaultMonitorRegex);
      expect(backend.monitorStopped, isTrue);
      expect(jsonLines(out).map((Map<String, dynamic> l) => l['result']['id']),
          <String>['1', '2']);
    });

    test('monitor stops after --monitor-timeout', () async {
      final int code =
          await runner(monitorTimeout: const Duration(milliseconds: 50))
              .run('/monitor ping');

      expect(code, ExitCodes.success);
      expect(backend.lastMonitorRegex, 'ping');
      expect(out.toString(), isEmpty);
    });

    test('monitor stops on the stop signal', () async {
      final Completer<void> stop = Completer<void>();
      final Future<int> result =
          runner(stopSignal: stop.future).run('/monitor');
      backend.monitorController.add(<String, Object?>{'id': 'x'});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      stop.complete();

      expect(await result, ExitCodes.success);
      expect(out.toString(), '{"id":"x"}\n');
    });

    test('a stop signal during monitor ends the run with exit code 0',
        () async {
      final Completer<void> stop = Completer<void>();
      backend.records['a.demo@alice'] = '1';
      final Future<int> result = runner(stopSignal: stop.future).runAll(
          <String>['/get a.demo@alice', '/monitor', '/put b.demo@alice 2']);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      stop.complete();

      expect(await result, ExitCodes.success);
      expect(err.toString(), isEmpty);
      expect(out.toString(), '1\n');
      expect(backend.records.keys, <String>['a.demo@alice']);
    });

    test('monitor stream errors fail the command', () async {
      final Future<int> result = runner().run('/monitor');
      backend.monitorController.addError(StateError('connection lost'));

      expect(await result, ExitCodes.commandFailed);
      expect(err.toString(), contains('connection lost'));
    });
  });

  group('json mode', () {
    test('errors go to stderr as JSON', () async {
      final int code = await runner(json: true).run('/get missing.demo@alice');

      expect(code, ExitCodes.commandFailed);
      expect(out.toString(), isEmpty);
      final Map<String, dynamic> error =
          jsonDecode(err.toString().trim()) as Map<String, dynamic>;
      expect(error['ok'], isFalse);
      expect(error['exitCode'], ExitCodes.commandFailed);
      expect(error['command'], '/get missing.demo@alice');
    });

    test('put returns the key', () async {
      await runner(json: true).run('/put note.demo@alice v');

      expect(jsonLines(out).single['result'],
          <String, Object?>{'atKey': 'note.demo@alice'});
    });
  });

  group('help and quit', () {
    test('help prints the REPL help without ANSI codes', () async {
      final int code = await runner().run('/help');

      expect(code, ExitCodes.success);
      expect(out.toString(), contains('/notify'));
      expect(out.toString(), isNot(contains('\x1B[')));
    });

    test('quit succeeds without output', () async {
      expect(await runner().run('/quit'), ExitCodes.success);
      expect(await runner().run('/q'), ExitCodes.success);
      expect(out.toString(), isEmpty);
    });
  });
}
