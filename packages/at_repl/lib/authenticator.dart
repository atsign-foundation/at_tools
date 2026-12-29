import 'dart:io';

import 'package:at_client/at_client.dart';
import 'package:at_onboarding_cli/at_onboarding_cli.dart';
import 'package:at_repl/keys_file_resolver.dart';
import 'package:at_repl/repl_exception.dart';

class Authenticator {
  static const String namespace = 'at_repl';

  final KeysFileResolver _resolver;

  Authenticator({KeysFileResolver? resolver})
      : _resolver = resolver ?? KeysFileResolver();

  Future<AtClient> authenticate({
    required AtRootDomain rootDomain,
    required String atSign,
    String? keysPath,
    String? storageDirectory,
  }) async {
    final String keysFile = _resolver.resolve(keysPath, atSign);
    if (!File(keysFile).existsSync()) {
      throw REPLException('atKeys file not found: $keysFile');
    }

    final AtOnboardingPreference pref = AtOnboardingPreference()
      ..namespace = namespace
      ..rootDomain = rootDomain.rootDomain
      ..rootPort = rootDomain.rootPort
      ..atKeysFilePath = keysFile;
    if (storageDirectory != null) {
      pref
        ..hiveStoragePath = '$storageDirectory${Platform.pathSeparator}hive'
        ..commitLogPath = '$storageDirectory${Platform.pathSeparator}commitLog'
        ..downloadPath = '$storageDirectory${Platform.pathSeparator}files';
    }

    final AtOnboardingService service = AtOnboardingServiceImpl(atSign, pref);
    final bool success = await service.authenticate();
    final AtClient? atClient = service.atClient;
    if (!success || atClient == null) {
      throw REPLException('Authentication failed for $atSign');
    }
    return atClient;
  }
}
