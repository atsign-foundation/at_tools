import 'dart:io';

import 'package:at_utils/at_utils.dart';

class KeysFileResolver {
  final Map<String, String> _environment;
  final String _separator;

  KeysFileResolver({Map<String, String>? environment, String? separator})
      : _environment = environment ?? Platform.environment,
        _separator = separator ?? Platform.pathSeparator;

  String resolve(String? keysPath, String atSign) {
    final String normalizedAtSign = AtUtils.fixAtSign(atSign);
    final String fileName = '${normalizedAtSign}_key.atKeys';
    final String trimmed = keysPath?.trim() ?? '';
    if (trimmed.isEmpty) {
      final String home = _homeDirectory() ?? '~';
      return [home, '.atsign', 'keys', fileName].join(_separator);
    }

    final String expanded = _expandHomeDirectory(trimmed);
    if (expanded.toLowerCase().endsWith('.atkeys')) {
      return expanded;
    }

    final bool hasTrailingSeparator =
        expanded.endsWith('/') || expanded.endsWith('\\');
    final String dir = hasTrailingSeparator ? expanded : '$expanded$_separator';
    return '$dir$fileName';
  }

  String _expandHomeDirectory(String path) {
    if (!path.startsWith('~')) {
      return path;
    }
    final String? home = _homeDirectory();
    if (home == null) {
      return path;
    }
    if (path == '~') {
      return home;
    }
    return path.replaceFirst('~', home);
  }

  String? _homeDirectory() {
    final String? home = _environment['HOME'] ?? _environment['USERPROFILE'];
    if (home == null || home.isEmpty) {
      return null;
    }
    return home;
  }
}
