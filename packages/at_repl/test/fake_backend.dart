import 'dart:async';

import 'package:at_commons/at_commons.dart';
import 'package:at_repl/repl_backend.dart';

class FakeBackend implements ReplBackend {
  final Map<String, String> records = <String, String>{};
  final Map<String, String> verbResponses = <String, String>{};
  final List<String> executedVerbs = <String>[];
  final List<(String, String)> notifications = <(String, String)>[];
  final StreamController<Map<String, Object?>> monitorController =
      StreamController<Map<String, Object?>>();
  String? lastMonitorRegex;
  bool monitorStopped = false;
  bool putResult = true;
  Completer<void>? scanGate;

  @override
  Future<List<String>> scan(String? regex) async {
    await scanGate?.future;
    final RegExp? pattern = regex == null ? null : RegExp(regex);
    return records.keys
        .where((String key) => pattern == null || pattern.hasMatch(key))
        .toList();
  }

  @override
  Future<String?> get(String atKey) async {
    if (!records.containsKey(atKey)) {
      throw AtKeyNotFoundException('$atKey does not exist');
    }
    return records[atKey];
  }

  @override
  Future<bool> put(String atKey, String value) async {
    if (putResult) {
      records[atKey] = value;
    }
    return putResult;
  }

  @override
  Future<bool> delete(String atKey) async {
    return records.remove(atKey) != null;
  }

  @override
  Future<String> notify(String atKey, String value) async {
    notifications.add((atKey, value));
    return 'notification-${notifications.length}';
  }

  @override
  Future<String> executeVerb(String command) async {
    executedVerbs.add(command);
    final String? response = verbResponses[command];
    if (response == null) {
      throw AtException('no response for $command');
    }
    return response;
  }

  @override
  Stream<Map<String, Object?>> monitor(String regex) {
    lastMonitorRegex = regex;
    return monitorController.stream;
  }

  @override
  Future<void> stopMonitor() async {
    monitorStopped = true;
  }
}
