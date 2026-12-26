import 'package:at_repl/cli_options.dart';
import 'package:test/test.dart';

void main() {
  group('CliOptions.parse', () {
    test('defaults', () {
      final CliOptions options = CliOptions.parse(<String>['-a', 'alice']);

      expect(options.atSign, '@alice');
      expect(options.rootDomain.rootDomain, 'root.atsign.org');
      expect(options.rootDomain.rootPort, 64);
      expect(options.keysPath, isNull);
      expect(options.commands, isEmpty);
      expect(options.isSingleMode, isFalse);
      expect(options.json, isFalse);
      expect(options.verbose, isFalse);
    });

    test('every option and alias', () {
      final List<List<String>> variants = <List<String>>[
        <String>['--atSign', '@alice'],
        <String>['--atsign', '@alice'],
      ];
      for (final List<String> args in variants) {
        expect(CliOptions.parse(args).atSign, '@alice');
      }

      for (final String flag in <String>[
        '-r',
        '--root-domain',
        '--rootDomain',
        '--root-url',
        '--rootUrl',
      ]) {
        final CliOptions options =
            CliOptions.parse(<String>['-a', '@alice', flag, 'vip.ve:1234']);
        expect(options.rootDomain.rootDomain, 'vip.ve');
        expect(options.rootDomain.rootPort, 1234);
      }

      for (final String flag in <String>[
        '-k',
        '--key-file',
        '--keys',
        '--keys-file',
      ]) {
        expect(CliOptions.parse(<String>['-a', '@alice', flag, '/k']).keysPath,
            '/k');
      }
    });

    test('root domain formats', () {
      final Map<String, (String, int)> cases = <String, (String, int)>{
        'root.example.com': ('root.example.com', 64),
        'root.example.com:99': ('root.example.com', 99),
        'proxy:relay.example.com': ('proxy:relay.example.com', 64),
        'proxy:relay.example.com:443': ('proxy:relay.example.com', 443),
      };
      for (final MapEntry<String, (String, int)> entry in cases.entries) {
        final CliOptions options =
            CliOptions.parse(<String>['-a', '@alice', '-r', entry.key]);
        final (String host, int port) = entry.value;
        expect(options.rootDomain.rootDomain, host);
        expect(options.rootDomain.rootPort, port);
      }
    });

    test('single mode options', () {
      final CliOptions options = CliOptions.parse(<String>[
        '-a',
        '@alice',
        '-c',
        '/put a.b@alice x, y',
        '--command',
        'scan',
        '--json',
        '--monitor-timeout',
        '5',
        '--monitor-count',
        '2',
        '-v',
      ]);

      expect(options.commands, <String>['/put a.b@alice x, y', 'scan']);
      expect(options.isSingleMode, isTrue);
      expect(options.json, isTrue);
      expect(options.monitorTimeout, const Duration(seconds: 5));
      expect(options.monitorCount, 2);
      expect(options.verbose, isTrue);
    });

    test('help and version do not need an atSign', () {
      expect(CliOptions.parse(<String>['-h']).showHelp, isTrue);
      expect(CliOptions.parse(<String>['--help']).showHelp, isTrue);
      expect(CliOptions.parse(<String>['-V']).showVersion, isTrue);
      expect(CliOptions.parse(<String>['--version']).showVersion, isTrue);
    });

    final Map<String, List<String>> errors = <String, List<String>>{
      'missing atSign': <String>['-c', 'scan'],
      'invalid atSign': <String>['-a', 'a@b@c'],
      'invalid root port': <String>['-a', '@alice', '-r', 'host:notaport'],
      'invalid root format': <String>['-a', '@alice', '-r', 'a:b:c'],
      'unknown option': <String>['-a', '@alice', '--nope'],
      'stray argument': <String>['-a', '@alice', 'scan'],
      'zero monitor count': <String>[
        '-a',
        '@alice',
        '-c',
        '/monitor',
        '--monitor-count',
        '0'
      ],
      'bad monitor timeout': <String>[
        '-a',
        '@alice',
        '-c',
        '/monitor',
        '--monitor-timeout',
        'soon'
      ],
      'json without command': <String>['-a', '@alice', '--json'],
      'monitor count without command': <String>[
        '-a',
        '@alice',
        '--monitor-count',
        '1'
      ],
      'negated help': <String>['--no-help'],
    };
    for (final MapEntry<String, List<String>> entry in errors.entries) {
      test('rejects ${entry.key}', () {
        expect(() => CliOptions.parse(entry.value),
            throwsA(isA<FormatException>()));
      });
    }
  });

  group('CliOptions.usage', () {
    test('documents every option, command and exit code', () {
      final String usage = CliOptions.usage();

      for (final String text in <String>[
        '--atSign',
        '--atsign',
        '--root-domain',
        '--rootDomain',
        '--root-url',
        '--rootUrl',
        '--key-file',
        '--keys',
        '--keys-file',
        '--command',
        '--json',
        '--monitor-timeout',
        '--monitor-count',
        '--verbose',
        '--help',
        '--version',
        '/scan',
        '/get',
        '/put',
        '/delete',
        '/notify',
        '/inspect',
        '/inspect_notify',
        '/monitor',
        '/help',
        '/quit',
        '64',
        '130',
      ]) {
        expect(usage, contains(text));
      }
      expect(usage, isNot(contains('[no-]')));
    });

    test('fits in 80 columns', () {
      for (final String line in CliOptions.usage().split('\n')) {
        expect(line.length, lessThanOrEqualTo(80), reason: line);
      }
    });
  });
}
