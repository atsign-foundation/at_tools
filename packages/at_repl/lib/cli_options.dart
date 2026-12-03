import 'package:args/args.dart';
import 'package:at_commons/at_commons.dart' hide StringBuffer;

class CliOptions {
  static const String defaultRootDomain = 'root.atsign.org:64';

  static const List<String> _header = <String>[
    'Usage: at_repl -a <atSign> [options]',
    '       at_repl -a <atSign> [options] -c <command> [-c <command> ...]',
    '',
    'Without -c, at_repl starts an interactive REPL. With -c, it authenticates,',
    'runs each command in order, prints results on stdout and errors on stderr,',
    'then exits.',
    '',
    'Options:',
  ];

  static const List<String> _footer = <String>[
    '',
    'Commands (interactive, or as the value of -c):',
    '  /scan [regex]            List record keys, optionally filtered by regex',
    '  /get <atKey>             Print the decrypted value of a record',
    '  /put <atKey> <value>     Create or update a record',
    '  /delete <atKey>          Delete a record',
    '  /notify <atKey> <value>  Send an encrypted update notification to the',
    "                           key's sharedWith atSign",
    '  /inspect [regex]         Interactive: browse keys. With -c: list keys,',
    '                           hiding shared_key, publickey and signing keys',
    '                           unless a regex is given',
    '  /inspect_notify          Interactive: browse notifications. With -c:',
    '                           list them (notify:list)',
    '  /monitor [regex]         Print incoming notifications (default skips',
    '                           statsNotification)',
    '  /help                    Show the REPL command help',
    '  /q, /quit                Quit',
    '  <verb>                   Anything else is sent as a raw protocol verb,',
    '                           e.g. "scan", "llookup:phone.wavi@alice",',
    '                           "notify:list", "stats"',
    '',
    'Exit codes with -c:',
    '  0   every command succeeded',
    '  1   a command failed (error response, key not found, rejected update)',
    '  2   authentication or connection failed',
    '  64  usage error (bad option or command syntax)',
    '  130 interrupted by SIGINT or SIGTERM (except during /monitor)',
  ];

  final String? atSign;
  final AtRootDomain rootDomain;
  final String? keysPath;
  final List<String> commands;
  final bool json;
  final Duration? monitorTimeout;
  final int? monitorCount;
  final bool verbose;
  final bool showHelp;
  final bool showVersion;

  const CliOptions({
    required this.atSign,
    required this.rootDomain,
    required this.keysPath,
    required this.commands,
    required this.json,
    required this.monitorTimeout,
    required this.monitorCount,
    required this.verbose,
    required this.showHelp,
    required this.showVersion,
  });

  bool get isSingleMode => commands.isNotEmpty;

  static ArgParser buildParser() {
    return ArgParser(usageLineLength: 80)
      ..addOption('atSign',
          abbr: 'a',
          aliases: ['atsign'],
          valueHelp: 'atSign',
          help: 'Required. The atSign to authenticate as, e.g. @alice. '
              'Alias: --atsign')
      ..addOption('root-domain',
          abbr: 'r',
          aliases: ['rootUrl', 'rootDomain', 'root-url'],
          valueHelp: 'host[:port]',
          defaultsTo: defaultRootDomain,
          help: 'Root server used to find the atServer. Formats: host, '
              'host:port, proxy:host, proxy:host:port (port defaults to 64). '
              'Aliases: --rootDomain, --root-url, --rootUrl')
      ..addOption('key-file',
          abbr: 'k',
          aliases: ['keys', 'keys-file'],
          valueHelp: 'path',
          help: 'Path to the .atKeys file, or to a directory that holds '
              '<atSign>_key.atKeys. Defaults to '
              '~/.atsign/keys/<atSign>_key.atKeys. Aliases: --keys, '
              '--keys-file')
      ..addMultiOption('command',
          abbr: 'c',
          valueHelp: 'command',
          splitCommas: false,
          help: 'Run one REPL command or raw protocol verb and exit instead '
              'of starting the interactive REPL. Repeat to run several in '
              'order; the run stops at the first failure.')
      ..addFlag('json',
          negatable: false,
          help: 'With --command, print one JSON object per result on stdout '
              'and JSON errors on stderr.')
      ..addOption('monitor-timeout',
          valueHelp: 'seconds',
          help: 'With --command "/monitor", stop after this many seconds.')
      ..addOption('monitor-count',
          valueHelp: 'n',
          help: 'With --command "/monitor", stop after this many '
              'notifications.')
      ..addFlag('verbose',
          abbr: 'v', negatable: false, help: 'Log at info level to stderr.')
      ..addFlag('help',
          abbr: 'h', negatable: false, help: 'Show this help message.')
      ..addFlag('version',
          abbr: 'V', negatable: false, help: 'Show the at_repl version.');
  }

  static CliOptions parse(List<String> args) {
    final ArgResults results;
    try {
      results = buildParser().parse(args);
    } on ArgParserException catch (e) {
      throw FormatException(e.message);
    }

    if (results.rest.isNotEmpty) {
      throw FormatException(
          'Unexpected argument(s): ${results.rest.join(' ')}. '
          'Pass a command with -c "<command>".');
    }

    final bool showHelp = results['help'] as bool;
    final bool showVersion = results['version'] as bool;
    final List<String> commands = results['command'] as List<String>;
    final bool json = results['json'] as bool;
    final String rootUrl = results['root-domain'] as String;

    String? atSign;
    AtRootDomain rootDomain = AtRootDomain.atsignDomain;
    Duration? monitorTimeout;
    int? monitorCount;

    if (!showHelp && !showVersion) {
      atSign = _parseAtSign(results['atSign'] as String?);
      rootDomain = _parseRootDomain(rootUrl);
      final int? timeoutSeconds = _parsePositiveInt(
          results['monitor-timeout'] as String?, 'monitor-timeout');
      monitorTimeout =
          timeoutSeconds == null ? null : Duration(seconds: timeoutSeconds);
      monitorCount = _parsePositiveInt(
          results['monitor-count'] as String?, 'monitor-count');

      if (commands.isEmpty &&
          (json || monitorTimeout != null || monitorCount != null)) {
        throw FormatException(
            '--json, --monitor-timeout and --monitor-count need --command.');
      }
    }

    return CliOptions(
      atSign: atSign,
      rootDomain: rootDomain,
      keysPath: results['key-file'] as String?,
      commands: commands,
      json: json,
      monitorTimeout: monitorTimeout,
      monitorCount: monitorCount,
      verbose: results['verbose'] as bool,
      showHelp: showHelp,
      showVersion: showVersion,
    );
  }

  static String usage() {
    final StringBuffer buffer = StringBuffer();
    for (final String line in _header) {
      buffer.writeln(line);
    }
    buffer.writeln(buildParser().usage);
    for (final String line in _footer) {
      buffer.writeln(line);
    }
    return buffer.toString();
  }

  static String _parseAtSign(String? value) {
    if (value == null || value.trim().isEmpty) {
      throw FormatException('Option --atSign (-a) is required.');
    }
    try {
      return value.trim().toAtsign();
    } on AtException catch (e) {
      throw FormatException('Invalid atSign "$value": ${e.message}');
    }
  }

  static AtRootDomain _parseRootDomain(String value) {
    try {
      return AtRootDomain.parse(value);
    } on AtException catch (e) {
      throw FormatException('Invalid root domain "$value": ${e.message}');
    }
  }

  static int? _parsePositiveInt(String? value, String name) {
    if (value == null) {
      return null;
    }
    final int? parsed = int.tryParse(value);
    if (parsed == null || parsed < 1) {
      throw FormatException(
          '--$name must be a positive integer, got "$value".');
    }
    return parsed;
  }
}
