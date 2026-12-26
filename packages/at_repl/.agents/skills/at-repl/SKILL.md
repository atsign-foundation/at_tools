---
name: at-repl
description: Read, write, delete and scan AtRecords on an atServer, send and watch atProtocol notifications, and run raw atProtocol verbs (scan, llookup, lookup, plookup, update, delete, notify, notify:list, stats, info) with the at_repl CLI in one-shot mode. Use when an agent needs to inspect or change the records of an atSign, debug what an atServer holds, check a notification arrived, or script atServer operations from a shell.
---

# at_repl for agents

`at_repl` authenticates as an atSign with its `.atKeys` file and talks to that
atSign's atServer. Agents should always use **one-shot mode** (`-c`): it runs
the given commands, prints results on stdout, errors on stderr, and exits with
a meaningful code. Never start the interactive REPL from an agent; it waits on
stdin forever.

## Install and run

```sh
dart pub global activate at_repl        # puts at_repl in ~/.pub-cache/bin
at_repl --version
```

From a checkout of atsign-foundation/at_tools:

```sh
cd packages/at_repl
dart pub get
dart run bin/at_repl.dart --help
```

Every example below writes `at_repl`; use `dart run bin/at_repl.dart` instead
when running from source.

## Authentication

- `-a, --atSign <atSign>` (alias `--atsign`) is required. `alice` and
  `@alice` both work; it is lower-cased.
- `-k, --key-file <path>` (aliases `--keys`, `--keys-file`): either the
  `.atKeys` file itself or a directory holding `<atSign>_key.atKeys`. `~` is
  expanded. Default: `~/.atsign/keys/@alice_key.atKeys`.
- `-r, --root-domain <host[:port]>` (aliases `--rootDomain`, `--root-url`,
  `--rootUrl`): the root server used to find the atServer. Default
  `root.atsign.org:64`. Formats: `host`, `host:port`, `proxy:host`,
  `proxy:host:port`. Use `vip.ve.atsign.zone` for the virtual test
  environment, or the staging root for staging atSigns.
- A missing keys file or a failed PKAM authentication exits with code 2
  before any command runs. Nothing is printed on stdout.
- Authentication takes a few seconds per process. Batch several `-c` flags in
  one call instead of starting a process per command.

## One-shot mode

```sh
at_repl -a @alice -c "<command>" [-c "<command>" ...] [--json]
```

- Commands run in order. The run stops at the first failing command.
- Quote each command: values with spaces are fine inside the quotes.
- stdout carries only results. Logs (`-v, --verbose` raises them to info) and
  errors go to stderr.
- Each run uses a fresh temporary storage directory that is removed on exit,
  so parallel runs for the same atSign are safe and nothing is cached locally
  between runs.

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every command succeeded |
| 1 | a command failed: `error:` response, key not found, rejected update or delete, network error |
| 2 | authentication or connection failed (bad keys path, wrong root, PKAM failure) |
| 64 | usage error: bad option, unknown `/command`, missing argument, invalid regex, raw `monitor` verb |
| 130 | interrupted by SIGINT or SIGTERM outside `/monitor`; later commands are skipped, but an interrupted write may already have reached the atServer |

### Text output (default)

| Command | stdout |
| --- | --- |
| `/scan [regex]`, `/inspect [regex]` | one atKey per line |
| `/get <atKey>` | the decrypted value, exactly as stored (nothing for a null value) |
| `/put <atKey> <value>`, `/delete <atKey>` | the atKey |
| `/notify <atKey> <value>` | the notification id |
| `/inspect_notify`, `/monitor` | one JSON object per notification per line |
| `/help` | the REPL command help |
| `/q`, `/quit` | nothing |
| raw verb | the response with its `data:` prefix removed (JSON payloads trimmed) |

Errors print as `Error: <message>` on stderr.

### JSON output (`--json`)

Each result is one line on stdout:

```json
{"command":"/scan demo","ok":true,"result":["greeting.demo@alice"]}
```

Each failure is one line on stderr, and stdout gets nothing for it:

```json
{"command":"/get x.demo@alice","ok":false,"exitCode":1,"error":"AtKeyNotFoundException: ..."}
```

Option errors (exit 64) and authentication errors (exit 2) use the same shape
with `"command":null`.

`result` is a list of keys for `/scan` and `/inspect`, a string (or null) for
`/get`, `{"atKey": ...}` for `/put` and `/delete`, `{"atKey": ...,
"notificationId": ...}` for `/notify`, a list for `/inspect_notify`, one
notification object per line for `/monitor`, the help text for `/help`, null
for `/quit`, and for raw verbs the decoded JSON when the response is JSON,
otherwise the response string.

`--json`, `--monitor-timeout` and `--monitor-count` are rejected (exit 64)
without `-c`.

## How atKeys are named

An atKey is `[visibility:]<name>[.<namespace>]@<owner>`.

| Kind | Example | Who can read it | Stored as |
| --- | --- | --- | --- |
| self | `note.demo@alice` | only @alice | encrypted with @alice's self encryption key |
| shared | `@bob:note.demo@alice` | @alice and @bob | encrypted for @bob |
| public | `public:location.demo@alice` | anyone | plain text, signed |
| cached | `cached:@alice:note.demo@bob` | @alice | a copy of a key @bob shared with @alice |
| cached public | `cached:public:publickey@bob` | anyone | @alice's cached copy of @bob's public key |

- The **namespace** is the part after the last dot of the name:
  `profile.wavi@alice` has name `profile`, namespace `wavi`;
  `a.b.wavi@alice` has name `a.b`, namespace `wavi`.
  Use a namespace for anything you create; apps scope their data by it.
- A name with no dot has no namespace. at_repl does not add one for
  `/put`, `/get`, `/delete` or `/notify`, so the key is exactly what you type.
- The `@owner` of a key you write must be the authenticated atSign.
- Names starting with `_` are hidden keys. `/scan` shows them.
- Leave the key-pair records alone: `public:publickey@alice`,
  `public:signing_publickey@alice`, `@alice:signing_privatekey@alice`,
  `shared_key.bob@alice`, `@bob:shared_key@alice` and their `cached:`
  copies. Deleting one breaks encryption with other atSigns.

## CRUD on records

Prefer the `/` commands: they go through AtClient, which encrypts, decrypts,
signs and sets metadata. All of them act on the remote atServer directly.

```sh
# create or update
at_repl -a @alice -c "/put note.demo@alice remember the milk"
at_repl -a @alice -c "/put @bob:greeting.demo@alice hello bob"
at_repl -a @alice -c "/put public:status.demo@alice online"

# read (decrypted)
at_repl -a @alice -c "/get note.demo@alice"
at_repl -a @bob   -c "/get @bob:greeting.demo@alice"       # @bob reads what @alice shared
at_repl -a @bob   -c "/get public:status.demo@alice"       # anyone reads a public key

# list
at_repl -a @alice -c "/scan"                               # every key, hidden ones too
at_repl -a @alice -c "/scan \.demo@"                       # regex on the full key string
at_repl -a @alice -c "/inspect"                            # every key except key-pair records

# delete
at_repl -a @alice -c "/delete @bob:greeting.demo@alice"
```

- `/put` takes everything after the first space after the atKey as the value,
  spaces included. Pass JSON as one quoted value:
  `-c '/put config.demo@alice {"a": 1, "b": [2, 3]}'`.
  For newlines use shell quoting such as `$'line1\nline2'`.
- `/get` of a missing key exits 1 with `AtKeyNotFoundException`.
- `/scan [regex]` filters on the server. `/inspect [regex]` filters locally on
  the full key string and, without a regex, hides key-pair records.

## Raw protocol verbs

Anything that does not start with `/` is sent as an atProtocol verb on an
authenticated connection to the atServer. A trailing newline is added for you.

```sh
at_repl -a @alice -c "scan"                       # JSON list of keys
at_repl -a @alice -c "scan demo"                  # regex filter
at_repl -a @alice -c "scan:showHidden:true _"     # include hidden keys
at_repl -a @alice -c "llookup:public:status.demo@alice"
at_repl -a @alice -c "llookup:meta:note.demo@alice"   # metadata only
at_repl -a @alice -c "llookup:all:note.demo@alice"    # value, metadata, key
at_repl -a @alice -c "plookup:publickey@bob"           # another atSign's public key
at_repl -a @alice -c "lookup:greeting.demo@bob"        # key @bob shared with @alice
at_repl -a @alice -c "update:public:status.demo@alice online"
at_repl -a @alice -c "delete:public:status.demo@alice"
at_repl -a @alice -c "notify:list" -c "notify:list demo"
at_repl -a @alice -c "notify:status:<notificationId>"
at_repl -a @alice -c "notify:remove:<notificationId>"
at_repl -a @alice -c "stats" -c "stats:3" -c "info"
```

- `llookup` of a self or shared key and `lookup` return **ciphertext**. Use
  `/get` for the decrypted value.
- Raw `update` writes the value as given, unencrypted, with no encryption
  metadata. Only use it for `public:` keys; use `/put` for self and shared keys.
- An `error:` response exits 1 with the error on stderr.
- The raw `monitor` verb never returns, so it is rejected with exit 64. Use
  `/monitor`.
- Do not send `from:`, `pkam:`, `cram:` or `pol:`; the connection is already
  authenticated.

## Notifications

```sh
# send: encrypted for the key's sharedWith atSign; nothing is stored as a record
at_repl -a @alice -c "/notify @bob:ping.demo@alice hello"

# list the notifications @bob's atServer has received
at_repl -a @bob -c "/inspect_notify"
at_repl -a @bob --json -c "notify:list demo"

# wait for new notifications, decrypted, one JSON object per line
at_repl -a @bob --monitor-count 1 --monitor-timeout 60 -c "/monitor demo"
```

- `/notify` needs a shared key (`@recipient:...@me`); it returns once the own
  atServer has queued it. Check delivery with `notify:status:<id>` on the
  sender (`delivered`, `undelivered` and so on).
- `/monitor [regex]` subscribes on the server and decrypts values. Without a
  regex it skips `statsNotification`. It stops at `--monitor-count`
  notifications, after `--monitor-timeout` seconds, or on SIGINT/SIGTERM, and
  succeeds in each case. A signal also skips any later `-c` commands. With neither flag it runs until killed, so always pass
  at least one from an agent.
- Start `/monitor` before sending: it only reports notifications that arrive
  while it runs. To test end to end, run the monitor in the background, wait a
  few seconds for it to authenticate, then send.
- A notification an atSign sends to itself shows in `notify:list` but may not
  reach `/monitor`.
- Monitor output fields: `id`, `key`, `from`, `to`, `epochMillis`,
  `operation`, `messageType`, `isEncrypted`, `value`.

## Every option in `at_repl --help`

| Option | Notes |
| --- | --- |
| `-a, --atSign` (`--atsign`) | required unless `--help` or `--version` |
| `-r, --root-domain` (`--rootDomain`, `--root-url`, `--rootUrl`) | default `root.atsign.org:64` |
| `-k, --key-file` (`--keys`, `--keys-file`) | file or directory, default `~/.atsign/keys/<atSign>_key.atKeys` |
| `-c, --command` | repeatable; one-shot mode |
| `--json` | needs `-c` |
| `--monitor-timeout <seconds>` | positive integer, needs `-c` |
| `--monitor-count <n>` | positive integer, needs `-c` |
| `-v, --verbose` | info logs on stderr |
| `-h, --help` | prints usage on stdout, exit 0 |
| `-V, --version` | prints the version, exit 0 |

## Worked examples

Round trip a shared record between two atSigns you hold keys for:

```sh
at_repl -a @alice -c "/put @bob:greeting.demo@alice hi bob" -c "/scan demo"
at_repl -a @bob   -c "/get @bob:greeting.demo@alice"
at_repl -a @alice -c "/delete @bob:greeting.demo@alice"
```

Script a check with exit codes:

```sh
if value=$(at_repl -a @alice -c "/get config.demo@alice" 2>/dev/null); then
  echo "config is $value"
else
  echo "no config (exit $?)"
fi
```

Parse results with jq:

```sh
at_repl -a @alice --json -c "/scan demo" | jq -r '.result[]'
at_repl -a @alice --json -c "stats:3" | jq '.result'
```

Check what an atServer knows about a device's NoPorts records:

```sh
at_repl -a @device --json -c "/scan sshnp" -c "notify:list sshnp"
```

## Gotchas

- Key strings cannot contain spaces. Values can.
- Keys are lower case. AtClient lower-cases names and namespaces you type, so
  `/put Note.Demo@alice x` stores `note.demo@alice`. Raw verbs do not.
- `/scan` regexes run against the full key string, including `public:`,
  `@bob:` and `@alice`.
- An invalid regex is a usage error (exit 64), checked before contacting the
  server.
- A `-c` value that does not start with `/` is always a raw verb, so a typo
  like `-c "scan/demo"` goes to the server and fails there.
- `/put` overwrites without asking. Read first if you need to merge.
- `/delete` of a shared key removes @alice's copy; @bob may still hold a
  `cached:` copy until his atServer syncs the delete.
- The interactive REPL (no `-c`) shares `~/.atsign/at_onboarding_cli/storage/<atSign>` and
  holds a Hive lock on it; while one runs, another interactive session for the
  same atSign fails to start. One-shot runs are not affected.
- Results from `/get` are printed raw; a trailing newline is added by the
  CLI. `$(...)` strips it.
