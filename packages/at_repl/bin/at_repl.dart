import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:at_client/at_client.dart';
import 'package:at_repl/at_client_backend.dart';
import 'package:at_repl/authenticator.dart';
import 'package:at_repl/cli_options.dart';
import 'package:at_repl/exit_codes.dart';
import 'package:at_repl/repl.dart';
import 'package:at_repl/single_command_runner.dart';
import 'package:at_repl/src/version.dart';
import 'package:at_utils/at_utils.dart';
import 'package:io/ansi.dart';

Future<void> main(List<String> args) async {
  AtSignLogger.defaultLoggingHandler = AtSignLogger.stdErrLoggingHandler;

  final CliOptions options;
  try {
    options = CliOptions.parse(args);
  } on FormatException catch (e) {
    if (args.contains('--json')) {
      _report(true, e.message, ExitCodes.usage);
    } else {
      stderr.writeln('Error: ${e.message}');
      stderr.writeln();
      stderr.write(CliOptions.usage());
    }
    await _exit(ExitCodes.usage);
    return;
  }

  if (options.showHelp) {
    stdout.write(CliOptions.usage());
    return;
  }
  if (options.showVersion) {
    stdout.writeln(packageVersion);
    return;
  }

  AtSignLogger.root_level = options.verbose ? 'info' : 'shout';

  if (options.isSingleMode) {
    final Completer<int> result = Completer<int>();
    runZonedGuarded(() {
      _runSingle(options).then(result.complete);
    }, (Object error, StackTrace stackTrace) {
      if (options.verbose) {
        stderr.writeln('Background error: $error');
      }
    });
    await _exit(await result.future);
    return;
  }
  await _runInteractive(options);
}

Future<int> _runSingle(CliOptions options) async {
  final Future<void> stop = _stopSignal();
  Directory? storage;
  AtClient? atClient;
  try {
    storage = await Directory.systemTemp.createTemp('at_repl_storage_');
    try {
      atClient = await Future.any(<Future<AtClient?>>[
        Authenticator().authenticate(
          rootDomain: options.rootDomain,
          atSign: options.atSign!,
          keysPath: options.keysPath,
          storageDirectory: storage.path,
        ),
        stop.then((_) => null),
      ]);
    } catch (e) {
      return _report(
          options.json,
          'authentication failed for ${options.atSign}: $e',
          ExitCodes.authenticationFailed);
    }
    if (atClient == null) {
      return _report(options.json, 'Interrupted.', ExitCodes.interrupted);
    }

    final SingleCommandRunner runner = SingleCommandRunner(
      AtClientBackend(atClient),
      out: stdout,
      err: stderr,
      json: options.json,
      monitorTimeout: options.monitorTimeout,
      monitorCount: options.monitorCount,
      stopSignal: stop,
    );
    return await runner.runAll(options.commands);
  } catch (e) {
    return _report(options.json, '$e', ExitCodes.commandFailed);
  } finally {
    try {
      await atClient?.stop();
    } catch (_) {}
    try {
      await storage?.delete(recursive: true);
    } catch (_) {}
  }
}

int _report(bool json, String message, int code) {
  if (json) {
    stderr.writeln(jsonEncode(<String, Object?>{
      'command': null,
      'ok': false,
      'exitCode': code,
      'error': message,
    }));
  } else {
    stderr.writeln('Error: $message');
  }
  return code;
}

Future<void> _runInteractive(CliOptions options) async {
  final REPL repl = REPL();
  repl.outputStream.writeln(blue.wrap(
      "Starting at_repl with Atsign: ${options.atSign} (${options.rootDomain.rootDomain}:${options.rootDomain.rootPort}) ..."));
  try {
    await repl.authenticate(
        rootDomain: options.rootDomain,
        atSign: options.atSign!,
        keysPath: options.keysPath);
  } catch (e) {
    stderr.writeln(
        red.wrap('Error: authentication failed for ${options.atSign}: $e'));
    await _exit(ExitCodes.authenticationFailed);
    return;
  }
  repl.start();
}

Future<void> _stopSignal() {
  final List<Stream<ProcessSignal>> signals = <Stream<ProcessSignal>>[
    ProcessSignal.sigint.watch(),
    if (!Platform.isWindows) ProcessSignal.sigterm.watch(),
  ];
  final Completer<void> stopped = Completer<void>();
  final List<StreamSubscription<ProcessSignal>> subscriptions =
      <StreamSubscription<ProcessSignal>>[];
  for (final Stream<ProcessSignal> signal in signals) {
    subscriptions.add(signal.listen((_) {
      for (final StreamSubscription<ProcessSignal> s in subscriptions) {
        unawaited(s.cancel());
      }
      if (!stopped.isCompleted) {
        stopped.complete();
      }
    }));
  }
  return stopped.future;
}

Future<void> _exit(int code) async {
  await stdout.flush();
  await stderr.flush();
  exit(code);
}
