import 'dart:io';
import 'package:at_client/at_client.dart';
import 'package:io/ansi.dart';

Future<String> notify(AtClient atClient,
    {required String atKeyStr, required String value}) async {
  final AtKey atKey = AtKey.fromString(atKeyStr);
  atKey.metadata.namespaceAware = false;
  if (atKey.sharedWith == null || atKey.sharedWith!.isEmpty) {
    throw ArgumentError(
        'notify needs a shared key such as @bob:message.app@alice, got $atKeyStr');
  }
  final NotificationResult result = await atClient.notificationService.notify(
      NotificationParams.forUpdate(atKey, value: value),
      waitForFinalDeliveryStatus: false,
      checkForFinalDeliveryStatus: false);
  if (result.atClientException != null) {
    throw result.atClientException!;
  }
  return result.notificationID;
}

Future<void> handleNotify(
    String input, AtClient atClient, IOSink outputStream) async {
  final List<String> parts = input.split(' ');
  if (parts.length < 3) {
    outputStream.writeln(red.wrap("Usage: /notify <atKey> <value>"));
    return;
  }
  final String atKeyStr = parts[1];
  final String value = parts.sublist(2).join(' ');

  try {
    final String id = await notify(atClient, atKeyStr: atKeyStr, value: value);
    outputStream.writeln(green.wrap("Notification sent: $id"));
  } catch (e) {
    outputStream.writeln(red.wrap("Error sending notification: $e"));
  }
}
