import 'dart:async';
import 'dart:convert';

import 'package:at_commons/at_commons.dart' hide StringBuffer;
import 'package:at_repl/command_usage_exception.dart';
import 'package:at_repl/constants.dart';
import 'package:at_repl/exit_codes.dart';
import 'package:at_repl/features/help.dart';
import 'package:at_repl/features/inspect_notifications.dart';
import 'package:at_repl/repl_backend.dart';
import 'package:io/ansi.dart';

class SingleCommandRunner {
  final ReplBackend _backend;
  final StringSink _out;
  final StringSink _err;
  final bool _json;
  final Duration? _monitorTimeout;
  final int? _monitorCount;
  final Future<void>? _stopSignal;
  bool _stopped = false;
  bool _silenced = false;

  SingleCommandRunner(
    this._backend, {
    required StringSink out,
    required StringSink err,
    bool json = false,
    Duration? monitorTimeout,
    int? monitorCount,
    Future<void>? stopSignal,
  })  : _out = out,
        _err = err,
        _json = json,
        _monitorTimeout = monitorTimeout,
        _monitorCount = monitorCount,
        _stopSignal = stopSignal {
    unawaited(stopSignal?.then((_) => _stopped = true));
  }

  Future<int> runAll(List<String> commands) async {
    for (final String command in commands) {
      if (_stopped) {
        return ExitCodes.interrupted;
      }
      final int code = await _runUntilStopped(command);
      if (code != ExitCodes.success || _stopped) {
        return code;
      }
    }
    return ExitCodes.success;
  }

  Future<int> run(String rawCommand) async {
    final String command = rawCommand.trim();
    try {
      await _dispatch(command);
      return ExitCodes.success;
    } on CommandUsageException catch (e) {
      return _fail(command, e.message, ExitCodes.usage);
    } on AtException catch (e) {
      return _fail(
          command, '${e.runtimeType}: ${e.message}', ExitCodes.commandFailed);
    } catch (e) {
      return _fail(command, '$e', ExitCodes.commandFailed);
    }
  }

  Future<void> _dispatch(String command) async {
    if (command.isEmpty) {
      throw CommandUsageException('Empty command.');
    }
    if (!command.startsWith('/')) {
      await _raw(command);
      return;
    }

    final String name = _commandName(command);
    final String rest = command.substring(name.length).trim();

    switch (name) {
      case '/help':
        _help(command);
      case '/q':
      case '/quit':
        _emit(command, null, const <String>[]);
      case '/scan':
        await _scan(command, rest);
      case '/get':
        await _get(command, rest);
      case '/put':
        await _put(command, rest);
      case '/delete':
        await _delete(command, rest);
      case '/notify':
        await _notify(command, rest);
      case '/inspect':
        await _inspect(command, rest);
      case '/inspect_notify':
        await _inspectNotify(command);
      case '/monitor':
        await _monitor(command, rest);
      default:
        throw CommandUsageException(
            'Unknown command: $name. Run with -c /help for the command list.');
    }
  }

  void _help(String command) {
    final StringBuffer buffer = StringBuffer();
    overrideAnsiOutput(false, () => printUsage(buffer));
    final String text = buffer.toString().trim();
    _emit(command, text, <String>[text]);
  }

  Future<void> _scan(String command, String rest) async {
    final String? regex = rest.isEmpty ? null : rest;
    if (regex != null) {
      _compile(regex);
    }
    final List<String> keys = await _backend.scan(regex);
    _emit(command, keys, keys);
  }

  Future<void> _get(String command, String rest) async {
    final String atKey = _singleArgument(rest, '/get <atKey>');
    final String? value = await _backend.get(atKey);
    _emit(command, value, value == null ? const <String>[] : <String>[value]);
  }

  Future<void> _put(String command, String rest) async {
    final (String atKey, String value) =
        _keyAndValue(rest, '/put <atKey> <value>');
    final bool ok = await _backend.put(atKey, value);
    if (!ok) {
      throw StateError('The atServer did not store $atKey');
    }
    _emit(command, <String, Object?>{'atKey': atKey}, <String>[atKey]);
  }

  Future<void> _delete(String command, String rest) async {
    final String atKey = _singleArgument(rest, '/delete <atKey>');
    final bool ok = await _backend.delete(atKey);
    if (!ok) {
      throw StateError('The atServer did not delete $atKey');
    }
    _emit(command, <String, Object?>{'atKey': atKey}, <String>[atKey]);
  }

  Future<void> _notify(String command, String rest) async {
    final (String atKey, String value) =
        _keyAndValue(rest, '/notify <atKey> <value>');
    final String id = await _backend.notify(atKey, value);
    _emit(command, <String, Object?>{'atKey': atKey, 'notificationId': id},
        <String>[id]);
  }

  Future<void> _inspect(String command, String rest) async {
    final RegExp regex = _compile(rest.isEmpty ? defaultInspectRegex : rest);
    final List<String> keys = (await _backend.scan(null))
        .where((String key) => regex.hasMatch(key))
        .toList();
    _emit(command, keys, keys);
  }

  Future<void> _inspectNotify(String command) async {
    final String response = await _backend.executeVerb('notify:list');
    _throwIfError(response);
    final String data = _stripData(response).trim();
    final List<Map<String, dynamic>> notifications =
        data.isEmpty || data == 'null'
            ? <Map<String, dynamic>>[]
            : parseNotifications(data);
    _emit(command, notifications,
        notifications.map((Map<String, dynamic> n) => jsonEncode(n)).toList());
  }

  Future<void> _monitor(String command, String rest) async {
    final String regex = rest.isEmpty ? defaultMonitorRegex : rest;
    _compile(regex);

    final Completer<void> done = Completer<void>();
    int received = 0;

    void finish([Object? error]) {
      if (done.isCompleted) {
        return;
      }
      if (error == null) {
        done.complete();
      } else {
        done.completeError(error);
      }
    }

    final StreamSubscription<Map<String, Object?>> subscription =
        _backend.monitor(regex).listen(
      (Map<String, Object?> notification) {
        if (done.isCompleted) {
          return;
        }
        _emit(command, notification, <String>[jsonEncode(notification)]);
        received++;
        final int? limit = _monitorCount;
        if (limit != null && received >= limit) {
          finish();
        }
      },
      onError: (Object error) => finish(error),
      onDone: finish,
    );
    final Duration? timeout = _monitorTimeout;
    final Timer? timer = timeout == null ? null : Timer(timeout, finish);
    unawaited(_stopSignal?.then((_) => finish()));

    try {
      await done.future;
    } finally {
      timer?.cancel();
      await subscription.cancel();
      await _backend.stopMonitor();
    }
  }

  Future<void> _raw(String command) async {
    final String verb = command.split(RegExp(r'[:\s]')).first;
    if (verb == 'monitor') {
      throw CommandUsageException(
          'The raw monitor verb never returns. Use "/monitor [regex]" with '
          '--monitor-timeout or --monitor-count instead.');
    }
    final String response = await _backend.executeVerb(command);
    _throwIfError(response);
    final String data = _stripData(response);
    final Object? decoded = _tryDecode(data);
    _emit(command, decoded, <String>[decoded is String ? data : data.trim()]);
  }

  Future<int> _runUntilStopped(String command) {
    final Future<void>? stop = _stopSignal;
    if (stop == null || _commandName(command.trim()) == '/monitor') {
      return run(command);
    }
    bool finished = false;
    return Future.any(<Future<int>>[
      run(command).whenComplete(() => finished = true),
      stop.then((_) {
        if (finished) {
          return ExitCodes.success;
        }
        final int code =
            _fail(command.trim(), 'Interrupted.', ExitCodes.interrupted);
        _silenced = true;
        return code;
      }),
    ]);
  }

  String _commandName(String command) {
    final int space = command.indexOf(RegExp(r'\s'));
    return space == -1 ? command : command.substring(0, space);
  }

  void _emit(String command, Object? result, List<String> lines) {
    if (_silenced) {
      return;
    }
    if (_json) {
      _out.writeln(jsonEncode(
          <String, Object?>{'command': command, 'ok': true, 'result': result}));
      return;
    }
    for (final String line in lines) {
      _out.writeln(line);
    }
  }

  int _fail(String command, String message, int code) {
    if (_silenced) {
      return code;
    }
    if (_json) {
      _err.writeln(jsonEncode(<String, Object?>{
        'command': command,
        'ok': false,
        'exitCode': code,
        'error': message,
      }));
    } else {
      _err.writeln('Error: $message');
    }
    return code;
  }

  String _singleArgument(String rest, String usage) {
    if (rest.isEmpty || rest.contains(RegExp(r'\s'))) {
      throw CommandUsageException('Usage: $usage');
    }
    return rest;
  }

  (String, String) _keyAndValue(String rest, String usage) {
    final int space = rest.indexOf(' ');
    if (space == -1) {
      throw CommandUsageException('Usage: $usage');
    }
    final String atKey = rest.substring(0, space);
    final String value = rest.substring(space + 1);
    if (atKey.isEmpty || value.isEmpty) {
      throw CommandUsageException('Usage: $usage');
    }
    return (atKey, value);
  }

  RegExp _compile(String regex) {
    try {
      return RegExp(regex);
    } on FormatException catch (e) {
      throw CommandUsageException('Invalid regex "$regex": ${e.message}');
    }
  }

  void _throwIfError(String response) {
    if (response.startsWith('error:')) {
      throw StateError(response);
    }
  }

  String _stripData(String response) {
    return response.startsWith('data:') ? response.substring(5) : response;
  }

  Object? _tryDecode(String data) {
    try {
      return jsonDecode(data);
    } on FormatException {
      return data;
    }
  }
}
