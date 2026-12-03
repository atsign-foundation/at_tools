import 'dart:convert';
import 'dart:io';

import 'package:at_repl/exit_codes.dart';
import 'package:at_repl/src/version.dart';
import 'package:test/test.dart';

void main() {
  Future<ProcessResult> runCli(List<String> args) {
    return Process.run(
        Platform.resolvedExecutable, <String>['bin/at_repl.dart', ...args]);
  }

  test('--help prints usage on stdout and exits 0', () async {
    final ProcessResult result = await runCli(<String>['--help']);

    expect(result.exitCode, ExitCodes.success);
    expect(result.stdout, contains('Usage: at_repl'));
    expect(result.stderr, isEmpty);
  });

  test('--version prints the version', () async {
    final ProcessResult result = await runCli(<String>['--version']);

    expect(result.exitCode, ExitCodes.success);
    expect((result.stdout as String).trim(), packageVersion);
  });

  test('a missing atSign is a usage error on stderr', () async {
    final ProcessResult result = await runCli(<String>['-c', 'scan']);

    expect(result.exitCode, ExitCodes.usage);
    expect(result.stdout, isEmpty);
    expect(result.stderr, contains('--atSign'));
  });

  test('--json reports a usage error as one JSON line', () async {
    final ProcessResult result = await runCli(<String>['--json', '-c', 'scan']);

    expect(result.exitCode, ExitCodes.usage);
    final Map<String, dynamic> error =
        jsonDecode((result.stderr as String).trim()) as Map<String, dynamic>;
    expect(error['ok'], isFalse);
    expect(error['exitCode'], ExitCodes.usage);
    expect(error['error'], contains('--atSign'));
  });

  test('a missing keys file is an authentication failure', () async {
    final Directory dir = await Directory.systemTemp.createTemp('at_repl_t_');
    addTearDown(() => dir.delete(recursive: true));

    final ProcessResult result =
        await runCli(<String>['-a', '@alice', '-k', dir.path, '-c', 'scan']);

    expect(result.exitCode, ExitCodes.authenticationFailed);
    expect(result.stdout, isEmpty);
    expect(result.stderr, contains('atKeys file not found'));
  });

  test('--json reports an authentication failure as JSON', () async {
    final Directory dir = await Directory.systemTemp.createTemp('at_repl_t_');
    addTearDown(() => dir.delete(recursive: true));

    final ProcessResult result = await runCli(
        <String>['-a', '@alice', '-k', dir.path, '--json', '-c', 'scan']);

    expect(result.exitCode, ExitCodes.authenticationFailed);
    final Map<String, dynamic> error =
        jsonDecode((result.stderr as String).trim()) as Map<String, dynamic>;
    expect(error['ok'], isFalse);
    expect(error['exitCode'], ExitCodes.authenticationFailed);
    expect(error['error'], contains('atKeys file not found'));
  });
}
