import 'package:at_client/at_client.dart';
import 'package:at_repl/features/delete.dart' as delete_feature;
import 'package:at_repl/features/get.dart' as get_feature;
import 'package:at_repl/features/notify.dart' as notify_feature;
import 'package:at_repl/features/put.dart' as put_feature;
import 'package:at_repl/features/scan.dart' as scan_feature;
import 'package:at_repl/repl_backend.dart';
import 'package:at_repl/repl_exception.dart';

class AtClientBackend implements ReplBackend {
  final AtClient _atClient;

  AtClientBackend(this._atClient);

  @override
  Future<List<String>> scan(String? regex) async {
    final List<AtKey> keys =
        await scan_feature.getAtKeys(_atClient, regex: regex);
    return keys.map((AtKey key) => key.toString()).toList();
  }

  @override
  Future<String?> get(String atKey) {
    return get_feature.get(_atClient, atKeyStr: atKey);
  }

  @override
  Future<bool> put(String atKey, String value) {
    return put_feature.put(_atClient, atKeyStr: atKey, value: value);
  }

  @override
  Future<bool> delete(String atKey) {
    return delete_feature.delete(_atClient, atKeyStr: atKey);
  }

  @override
  Future<String> notify(String atKey, String value) {
    return notify_feature.notify(_atClient, atKeyStr: atKey, value: value);
  }

  @override
  Future<String> executeVerb(String command) async {
    final String withNewline = command.endsWith('\n') ? command : '$command\n';
    final String? response = await _atClient
        .getRemoteSecondary()!
        .executeCommand(withNewline, auth: true);
    if (response == null) {
      throw REPLException('No response for command: $command');
    }
    return response;
  }

  @override
  Stream<Map<String, Object?>> monitor(String regex) {
    return _atClient.notificationService
        .subscribe(regex: regex, shouldDecrypt: true)
        .map(_toMap);
  }

  @override
  Future<void> stopMonitor() async {
    _atClient.notificationService.stopAllSubscriptions();
  }

  Map<String, Object?> _toMap(AtNotification notification) {
    return <String, Object?>{
      'id': notification.id,
      'key': notification.key,
      'from': notification.from,
      'to': notification.to,
      'epochMillis': notification.epochMillis,
      'operation': notification.operation,
      'messageType': notification.messageType,
      'isEncrypted': notification.isEncrypted,
      'value': notification.value,
    };
  }
}
