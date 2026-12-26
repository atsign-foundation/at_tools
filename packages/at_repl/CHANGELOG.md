## 2.2.0
- feat: `-c|--command` runs one REPL command or raw protocol verb (repeatable)
  and exits, with results on stdout, errors on stderr and exit codes
  0 (success), 1 (command failed), 2 (authentication failed), 64 (usage error),
  130 (interrupted by SIGINT or SIGTERM)
- feat: `--json` prints one JSON object per result in `--command` mode, and
  one JSON error object per failure on stderr, option and authentication
  errors included
- feat: `--monitor-timeout` and `--monitor-count` bound `/monitor` in
  `--command` mode, and SIGINT or SIGTERM ends it with exit code 0
- feat: `/notify <atKey> <value>` sends an encrypted update notification
- feat: `--atsign` alias and `-V` abbreviation for `--version`
- feat: agent skill at `.agents/skills/at-repl/SKILL.md`
- fix: a missing or invalid `--atSign` or root domain is a usage error instead
  of a crash, and failed authentication exits non-zero
- fix: `--help`, `--version` and `--verbose` are no longer shown as negatable,
  `--help` documents option aliases, defaults and commands
- fix: logs go to stderr instead of stdout
- fix: piped input no longer fails with "StreamSink is bound to a stream"
- fix: `/monitor` no longer crashes on notification values that are not JSON
- fix: `/help` lists `/help` instead of a bare `help` verb

## 2.1.0
- feat: `--key-file|-k option to specify key file`
- feat: `--version` to print at_repl version
- feat: root domain options: `--root-domain`, `--rootDomain`, `--root-url`, 
  `--rootUrl`, `-r`
- feat: support proxy servers in root domain

## 2.0.0

- feat: `/inspect` command
- feat: `/monitor [regex]` command
- feat `/inspect_notify` command

## 1.0.2

- feat: added tests
- feat: more verbose exceptions

## 1.0.1

- fix: improper formatting of shared keys
- fix: modified namespace formatting

## 1.0.0

- feat: initial version.
