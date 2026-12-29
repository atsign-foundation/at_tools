import 'package:at_repl/keys_file_resolver.dart';
import 'package:test/test.dart';

void main() {
  final KeysFileResolver resolver = KeysFileResolver(
      environment: <String, String>{'HOME': '/home/me'}, separator: '/');

  test('defaults to ~/.atsign/keys/<atSign>_key.atKeys', () {
    expect(resolver.resolve(null, 'alice'),
        '/home/me/.atsign/keys/@alice_key.atKeys');
    expect(resolver.resolve('  ', '@alice'),
        '/home/me/.atsign/keys/@alice_key.atKeys');
  });

  test('uses an .atKeys path as given', () {
    expect(resolver.resolve('/k/bob.atKeys', '@alice'), '/k/bob.atKeys');
    expect(resolver.resolve('/k/bob.ATKEYS', '@alice'), '/k/bob.ATKEYS');
  });

  test('treats any other path as a directory', () {
    expect(resolver.resolve('/k', '@alice'), '/k/@alice_key.atKeys');
    expect(resolver.resolve('/k/', '@alice'), '/k/@alice_key.atKeys');
  });

  test('expands ~', () {
    expect(resolver.resolve('~/keys', '@alice'),
        '/home/me/keys/@alice_key.atKeys');
    expect(resolver.resolve('~/a.atKeys', '@alice'), '/home/me/a.atKeys');
  });
}
