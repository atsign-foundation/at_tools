## at_repl

<a href="https://atsign.com#gh-light-mode-only"><img width=250px src="https://atsign.com/wp-content/uploads/2022/05/atsign-logo-horizontal-color2022.svg#gh-light-mode-only" alt="The Atsign Foundation"></a><a href="https://atsign.com#gh-dark-mode-only"><img width=250px src="https://atsign.com/wp-content/uploads/2023/08/atsign-logo-horizontal-reverse2022-Color.svg#gh-dark-mode-only" alt="The Atsign Foundation"></a>

[![pub package](https://img.shields.io/pub/v/at_repl)](https://pub.dev/packages/at_repl)
[![pub points](https://img.shields.io/badge/dynamic/json?url=https://pub.dev/api/packages/at_repl/score&label=pub%20score&query=grantedPoints)](https://pub.dev/packages/at_repl/score)
[![gitHub license](https://img.shields.io/badge/license-BSD3-blue.svg)](./LICENSE)

A CLI tool for interacting with an atServer using the atProtocol.

### Getting Started

Ensure you have your atSign keys. Keys are usually located in `$HOME/.atsign/keys`.

If you don't have an atSign, visit here <https://my.atsign.com/login>.

If the CLI application is available on [pub](https://pub.dev), activate globally via:

```sh
dart pub global activate at_repl
```

Or locally via:

```sh
cd packages/at_repl
dart pub global activate . -s path
```

### Usage

```sh
$ at_repl --help
Usage: at_repl -a <atSign> [options]
       at_repl -a <atSign> [options] -c <command> [-c <command> ...]

Without -c, at_repl starts an interactive REPL. With -c, it authenticates,
runs each command in order, prints results on stdout and errors on stderr,
then exits.

Options:
-a, --atSign=<atSign>              Required. The atSign to authenticate as, e.g.
                                   @alice. Alias: --atsign
-r, --root-domain=<host[:port]>    Root server used to find the atServer.
                                   Formats: host, host:port, proxy:host,
                                   proxy:host:port (port defaults to 64).
                                   Aliases: --rootDomain, --root-url, --rootUrl
                                   (defaults to "root.atsign.org:64")
-k, --key-file=<path>              Path to the .atKeys file, or to a directory
                                   that holds <atSign>_key.atKeys. Defaults to
                                   ~/.atsign/keys/<atSign>_key.atKeys. Aliases:
                                   --keys, --keys-file
-c, --command=<command>            Run one REPL command or raw protocol verb and
                                   exit instead of starting the interactive
                                   REPL. Repeat to run several in order; the run
                                   stops at the first failure.
    --json                         With --command, print one JSON object per
                                   result on stdout and JSON errors on stderr.
    --monitor-timeout=<seconds>    With --command "/monitor", stop after this
                                   many seconds.
    --monitor-count=<n>            With --command "/monitor", stop after this
                                   many notifications.
-v, --verbose                      Log at info level to stderr.
-h, --help                         Show this help message.
-V, --version                      Show the at_repl version.

Commands (interactive, or as the value of -c):
  /scan [regex]            List record keys, optionally filtered by regex
  /get <atKey>             Print the decrypted value of a record
  /put <atKey> <value>     Create or update a record
  /delete <atKey>          Delete a record
  /notify <atKey> <value>  Send an encrypted update notification to the
                           key's sharedWith atSign
  /inspect [regex]         Interactive: browse keys. With -c: list keys,
                           hiding shared_key, publickey and signing keys
                           unless a regex is given
  /inspect_notify          Interactive: browse notifications. With -c:
                           list them (notify:list)
  /monitor [regex]         Print incoming notifications (default skips
                           statsNotification)
  /help                    Show the REPL command help
  /q, /quit                Quit
  <verb>                   Anything else is sent as a raw protocol verb,
                           e.g. "scan", "llookup:phone.wavi@alice",
                           "notify:list", "stats"

Exit codes with -c:
  0   every command succeeded
  1   a command failed (error response, key not found, rejected update)
  2   authentication or connection failed
  64  usage error (bad option or command syntax)
  130 interrupted by SIGINT or SIGTERM (except during /monitor)
```

### One-shot commands

Pass `-c` to run commands without the interactive REPL. Each `-c` runs in
order and the run stops at the first failure. Results go to stdout, errors to
stderr, and the exit code says what happened.

```sh
at_repl -a @alice -c "/put @bob:greeting.demo@alice hello bob"
at_repl -a @alice -c "/get @bob:greeting.demo@alice"
at_repl -a @alice -c "/scan demo" -c "llookup:public:publickey@alice"
at_repl -a @alice --json -c "/scan demo"
at_repl -a @bob --monitor-count 1 --monitor-timeout 60 -c "/monitor demo"
```

With `--json`, every result is one line such as
`{"command":"/scan demo","ok":true,"result":["greeting.demo@alice"]}` and every
error is one line on stderr such as
`{"command":"/get x.demo@alice","ok":false,"exitCode":1,"error":"..."}`.

One-shot runs use a temporary local storage directory that is deleted on
exit, so several can run at the same time for the same atSign. The interactive
REPL uses the shared storage under `~/.atsign`, so only one interactive session
per atSign can run at a time.

### Agent skill

[.agents/skills/at-repl/SKILL.md](.agents/skills/at-repl/SKILL.md) teaches AI
agents how to read and write AtRecords with at_repl.

### Example Execution

![screenshot of usage](./example/image.png)
