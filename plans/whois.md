# Reimplementation plan for whois

The current `bin/whois` (Yiorgos Adamopoulos, 1999) has an empty
`License:` in its metadata, so it will be replaced by a new program
written the way `bin/bc` is: a modulino in `PerlPowerTools::whois`,
with Author brian d foy and License artistic2. This plan covers what
the BSD tool does, where the current program differs, and how to
build the new one in small steps that each turn some TODO tests into
passing tests.

The reference is current FreeBSD. Where the macOS whois differs, the
new program and the tests follow FreeBSD (see "macOS differs").

## Sources

The reference, read from `freebsd-src` `main` (no downloads):

* `usr.bin/whois/whois.c` at 0b8224d1 (2023-11-27, "Remove copyright
  strings ifdef'd out"). The last change in behavior is aa949e8a
  (2020-07-09, "whois: Handle referrals to rwhois servers").
* `usr.bin/whois/whois.1` at bdcbfde3 (2023-11-27, "usr.bin: Remove
  ancient SCCS tags."), `.Dd August 1, 2019`.
* `lib/libc/net/getaddrinfo.c` (`explore_numeric`, `get_canonname`),
  `lib/libc/net/gai_strerror.c`, and `lib/libc/stdlib/getopt.c`, for
  the canonical name of a numeric host and the error text.

For comparison:

* Apple's `adv_cmds` `whois/whois.c` (GitHub
  `apple-oss-distributions/adv_cmds`, `main`, last changed in
  60bc9ebf, "adv_cmds-199.0.1").
* The macOS binary `/usr/bin/whois` from adv_cmds-235 on macOS 15.7,
  and its man page, which is FreeBSD's whois.1.

### Where the expected results came from

| Tests                                                                   | From                                                             |
| ----------------------------------------------------------------------- | ---------------------------------------------------------------- |
| `files.t`, the 61 cases without a `NAME.source` file                    | running the macOS whois against the fake server                  |
| `files.t`: `numeric_host_plain`, `recurse_numeric_plain`, `bad_service` | reading FreeBSD whois.c and libc (each has a `NAME.source` file) |
| `choose_server.t`                                                       | reading FreeBSD whois.c (`whoiswhere[]`, `choose_server()`)      |
| `named_servers.t`                                                       | reading FreeBSD whois.c                                          |

Every captured case is one where Apple's whois.c and FreeBSD's do the
same thing, so the captures stand for FreeBSD too. The tests that
come from reading the source need real server names or behavior the
macOS whois doesn't have, so nothing could be captured for them.

## macOS differs

Apple's whois.c is FreeBSD's whois.c with these changes, and the
macOS libc differs in two places that whois depends on:

| Difference                                         | macOS                                                                                          | FreeBSD (reference)                          | Tests                                                     |
| -------------------------------------------------- | ---------------------------------------------------------------------------------------------- | -------------------------------------------- | --------------------------------------------------------- |
| `DEFAULT_PORT` (`#ifdef __APPLE__`)                | `nicname`                                                                                      | `whois`                                      | none; both are port 43 (`named_servers.t` accepts either) |
| `connect_to_any_host()` sets O_NONBLOCK with fcntl | yes                                                                                            | uses `SOCK_NONBLOCK`                         | none; same result                                         |
| `ai_canonname` for a numeric host (getaddrinfo)    | NULL, so whois crashes (SIGSEGV) in the Verisign check when the query has no space and no `-S` | the numeric string itself                    | `numeric_host_plain`, `recurse_numeric_plain`             |
| gai_strerror for EAI_SERVICE                       | `nodename nor servname provided, or not known`                                                 | `Service was not recognized for socket type` | `bad_service`                                             |
| gai_strerror for EAI_NONAME                        | `nodename nor servname provided, or not known`                                                 | `Name does not resolve`                      | none; needs DNS                                           |

The getopt messages (`illegal option -- x`, `option requires an
argument -- h`), the usage message, the exit statuses, the tables,
query formatting, output trimming, and referral handling are the same
in both.

## Tests

| File                         | What it checks                                                                                           |
| ---------------------------- | -------------------------------------------------------------------------------------------------------- |
| `t/whois/files.t`            | 64 cases in `t/data/whois`: run `bin/whois` against a fake server, compare stdout, stderr, exit, queries |
| `t/whois/choose_server.t`    | `PerlPowerTools::whois->choose_server(NAME)`, the default server for a name                              |
| `t/whois/named_servers.t`    | In-process runs where named servers (ARIN, DENIC, ...) are ports on the fake server                      |
| `t/whois/lib/harness.pl`     | Starts the fake server, runs a case, runs the modulino in-process with `PerlPowerTools::whois::Test`     |
| `t/whois/lib/fake_server.pl` | The fake whois server: ephemeral ports on 127.0.0.1, canned responses, a log of the query bytes          |

Nothing touches the network. The fake server runs in its own process
(started with IPC::Open3), listens on two or more ephemeral ports on
127.0.0.1, logs every query it gets, and sends each port's canned
response with CRLF line endings (or bare LF, on request).

A case in `t/data/whois` is `NAME.args` (one argument per line),
optional `NAME.env`, `NAME.server0` and `NAME.server1` (the
responses), and the expected `NAME.stdout.txt`, `NAME.stderr.txt`
(or `NAME.stderr.like`, a regex for errno-dependent text),
`NAME.exit`, and `NAME.queries`. `NAME.source` marks a case whose
expected results came from the source. The placeholders `%PORT0%`,
`%PORT1%`, `%CLOSED_PORT%`, and `%ETIMEDOUT%` get filled in at run
time. A `NAME.todo` file makes the case's checks TODO tests, and a
reason that starts with `SKIP` keeps the case from running at all,
because the current program would go to a real server on the network
(the three `env_*` cases, where the old `-p` means APNIC).

Every test, with the `.todo` files removed, passes against a
throwaway prototype written from FreeBSD's whois.c, so the tests and
the harness work. The prototype isn't part of this change.

## BSD behavior

### Synopsis

From whois.1:

    whois [-aAbfgiIklmPQrRS] [-c TLD | -h host] [-p port] [--] name ...

The usage message in whois.c, on standard error with exit status 64,
is:

    usage: whois [-aAbfgiIklmPQrRS] [-c country-code | -h hostname] [-p port] name ...

### Options

The getopt string is `aAbc:fgh:iIklmp:PQrRS`. Every option that picks
a server sets the same variable, so the last one wins, and `-h` is
just another one of them. `-c` is a separate variable, so `-c` with
any server option is a usage error, whatever the order.

| Option    | Meaning                                         | Server                  |
| --------- | ----------------------------------------------- | ----------------------- |
| `-a`      | ARIN                                            | `whois.arin.net`        |
| `-A`      | APNIC                                           | `whois.apnic.net`       |
| `-b`      | Network Abuse Clearinghouse                     | `whois.abuse.net`       |
| `-c TLD`  | country-class TLD server                        | `TLD.whois-servers.net` |
| `-f`      | AfriNIC                                         | `whois.afrinic.net`     |
| `-g`      | US non-military government                      | `whois.nic.gov`         |
| `-h HOST` | any host                                        | `HOST`                  |
| `-i`      | InterNIC                                        | `whois.internic.net`    |
| `-I`      | IANA                                            | `whois.iana.org`        |
| `-k`      | KRNIC                                           | `whois.krnic.net`       |
| `-l`      | LACNIC                                          | `whois.lacnic.net`      |
| `-m`      | Route Arbiter Database (RADB)                   | `whois.ra.net`          |
| `-p PORT` | port number or service name (default `whois`)   |                         |
| `-P`      | PeeringDB                                       | `whois.peeringdb.com`   |
| `-Q`      | quick: don't follow referrals                   |                         |
| `-r`      | RIPE                                            | `whois.ripe.net`        |
| `-R`      | recursive: follow referrals                     |                         |
| `-S`      | send the query and print the answer as they are |                         |

Option processing is BSD getopt: options can be bundled (`-Qh host`,
`-hhost`), option arguments can be attached (`-p4321`), `--` ends the
options, and the first argument that isn't an option ends them too,
so `whois -h host name -Q` queries `name` and `-Q`.

### Choosing the server

1. With `-c TLD`, every name goes to `TLD.whois-servers.net`.
2. With a server option, every name goes to that server.
3. Otherwise `WHOIS_SERVER`, then `RA_SERVER`, if set.
4. Otherwise `choose_server(name)`, from the `whoiswhere[]` table:
   the first suffix that matches the end of the name, ignoring case,
   where the name is longer than the suffix.

| Suffix    | Server                    |
| --------- | ------------------------- |
| `-ARIN`   | `whois.arin.net`          |
| `-NICAT`  | `at.whois-servers.net`    |
| `-NORID`  | `no.whois-servers.net`    |
| `-RIPE`   | `whois.ripe.net`          |
| `.ac.uk`  | `ac.uk.whois-servers.net` |
| `.gov.uk` | `ac.uk.whois-servers.net` |
| (empty)   | `whois.iana.org`          |

Only the empty name matches nothing. Then whois says `whois: no
default whois server` and exits 70 (EX_SOFTWARE).

Recursion is on only when nothing chose a server (case 4) and there
was no `-Q`, or when `-R` was given. `-R` wins over `-Q`. A server
from the environment counts as chosen, so it turns off recursion
like `-h` does.

### The query

The query goes out as one line ending in CRLF. Unless `-S` is on, it
changes for some servers, checked in this order:

| Server (hostname, ignoring case)                   | Condition                       | Sent                   |
| -------------------------------------------------- | ------------------------------- | ---------------------- |
| `whois.denic.de` or `de.whois-servers.net`         | all ASCII                       | `-T dn,ace QUERY`      |
| `whois.denic.de` or `de.whois-servers.net`         | some non-ASCII byte             | `-T dn QUERY`          |
| `whois.dk-hostmaster.dk` or `dk.whois-servers.net` |                                 | `--show-handles QUERY` |
| any                                                | the query has a space           | `QUERY`                |
| `whois.arin.net`                                   | `AS` (any case) and only digits | `+ a DIGITS`           |
| `whois.arin.net`                                   | anything else                   | `+ QUERY`              |
| canonical name is `whois.verisign-grs.com`         |                                 | `domain QUERY`         |
| any                                                |                                 | `QUERY`                |

The Verisign check uses the canonical name from getaddrinfo, not the
hostname, so `-c com` (`com.whois-servers.net`) gets it too.

### The answer

whois prints each line as it came, CR and all (`printf("%.*s")`).
Unless `-S` is on:

* A line that is exactly `-- \r\n` (Nominet) ends the answer and
  isn't printed.
* For `whois.arin.net` and `whois.ripe.net` (by hostname), lines that
  start with `#`, `%`, CR, or LF are skipped until the first other
  line. After that, a line that starts with `#` ends the answer.
* A line of at least 34 bytes that starts with `>>> Last update of
  WHOIS database:` or `Last update of WHOIS database:` (ignoring
  case) is printed, then a newline, and ends the answer.

### Referrals

With recursion on, whois looks at each printed line until it finds a
referral. It skips leading spaces (not tabs), then looks for one of
these prefixes, ignoring case. Only the first prefix that matches is
tried:

| Prefix                                 | From              |
| -------------------------------------- | ----------------- |
| `whois:`                               | IANA              |
| `Whois Server:`                        | Verisign and more |
| `Registrar WHOIS Server:`              | registrars        |
| `ReferralServer:  whois://`            | ARIN (two spaces) |
| `ReferralServer:  rwhois://`           | ARIN (two spaces) |
| `descr:          region. Please query` | AfriNIC           |

After the prefix and any spaces, the host is the run of letters,
digits, `.`, and `-`. An empty host means no referral from that line.
If `:` follows the host, 1 to 5 digits are the port; anything else
(no digits, six or more digits) means no referral from that line, and
the next lines still count. Without a port, the referral uses the
`-p` port (or the default), not the current one.

A line that is exactly `netname:        ERX-NETBLOCK\n` (APNIC) or
`netname:        NON-RIPE-NCC-MANAGED-ADDRESS-BLOCK\n` (RIPE), with a
bare LF, means "ask ARIN", if no referral came before it. whois.c
compares with `strncmp(buf, pattern, len)`, so a CRLF ending doesn't
match.

After the answer, whois remembers which of the RIRs (ARIN, RIPE,
APNIC, AfriNIC, LACNIC, in that order) it has asked for this name. If
the referral is to an RIR it already asked, it goes to the first RIR
it hasn't asked instead. A referral to the same hostname it just
asked (ignoring case, and ignoring the port) is dropped. Otherwise it
prints `# HOST`, a blank line, and asks HOST the same query. The
memory of RIRs starts over for each name.

### Exit status and errors

| Status | Name        | When                                                                     |
| ------ | ----------- | ------------------------------------------------------------------------ |
| 0      | EX_SUCCESS  | every name was looked up, whatever the servers said                      |
| 64     | EX_USAGE    | bad option, missing option argument, no names, `-c` with a server option |
| 68     | EX_NOHOST   | getaddrinfo failed: `whois: HOST: GAI_ERROR: ERRNO_TEXT` (`err()`)       |
| 70     | EX_SOFTWARE | no default server for a name: `whois: no default whois server`           |
| 71     | EX_OSERR    | couldn't connect: `whois: connect(): Operation timed out`                |

Getopt errors come before the usage message: `whois: illegal option
-- x` and `whois: option requires an argument -- h`.

whois stops at the first error, so a failed name stops the rest, and
a failed referral comes after the output that came before it
(`recurse_then_refused`).

### Edge cases

* `connect()` always reports ETIMEDOUT, even for a refused
  connection, since `connect_to_any_host()` sets `errno = ETIMEDOUT`
  when it runs out of addresses. The tests use `%ETIMEDOUT%`, the
  local text for that errno.
* A numeric server hostname works with any query: FreeBSD's
  getaddrinfo makes the numeric string the canonical name
  (`numeric_host_plain`, `recurse_numeric_plain`). The macOS whois
  crashes there instead (see "macOS differs").
* With `-h` and an empty name, whois sends a bare CRLF
  (`empty_query_with_host`). Without a server, the empty name is the
  "no default whois server" error.
* GAI_ERROR is FreeBSD's gai_strerror text, such as `Service was not
  recognized for socket type` for an unknown `-p` service
  (`bad_service`) and `Name does not resolve` for an unknown host.
  ERRNO_TEXT is whatever errno held afterward, so the tests don't
  check it.

## Gaps in the current bin/whois

| Gap                                                                                    | TODO tests                                                                                       |
| -------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------ |
| Not a modulino; no `PerlPowerTools::whois`                                             | all of `choose_server.t` and `named_servers.t`                                                   |
| `-p` means APNIC, not the port, so `-h` with `-p` is an "ambiguous host" error         | nearly every case in `files.t`; `named_servers.t` "port"                                         |
| Only `-6adprgh`; no `-A -b -c -f -i -I -k -l -m -P -Q -R -S`; `-6` and `-d` aren't BSD | `quick_flag`, `spam_me_*`, `numeric_host`, `country_and_host`; `named_servers.t` "options..."    |
| A second server option is an error instead of replacing the first                      | `last_host_wins`, `named_host_then_h`                                                            |
| Usage message differs and exits 1, not 64                                              | `usage_no_args`, `usage_no_name`, `bad_option`, `missing_argument`, `*_and_*`                    |
| Getopt::Std's `Unknown option: x`; no `option requires an argument` message            | `bad_option`, `missing_argument`                                                                 |
| Default server is `whois.internic.net`; no `choose_server`; ignores the environment    | `choose_server.t`, `no_default_server`, `env_*` (three are SKIP); `named_servers.t` "default..." |
| Never follows referrals; no RIR loop rules                                             | all `recurse_*`, `env_with_recurse`, `chopspam_then_referral`; `named_servers.t` "referrals..."  |
| Doesn't change the query for ARIN, DENIC, DK Hostmaster, or Verisign                   | `named_servers.t` "queries"                                                                      |
| Doesn't trim ARIN and RIPE comments, Nominet's `-- `, or the `Last update` notice      | `chopspam`, `chopspam_short`, `chopspam_case`, `nominet_end`; `named_servers.t` "ARIN and RIPE"  |
| Rejects an empty name ("empty domain name", exit 1)                                    | `empty_query_with_host`, `no_default_server`                                                     |
| Connect errors are `HOST: error` with exit 1, not `whois: connect(): ...` with 71      | `connection_refused`, `recurse_then_refused`                                                     |
| No EX_NOHOST (68) error with FreeBSD's gai_strerror text                               | `bad_service`                                                                                    |
| (a numeric `-h` with `-p` fails like every `-h` with `-p`)                             | `numeric_host_plain`, `recurse_numeric_plain`                                                    |

## Proposed structure

Follow `bin/bc`:

* `=begin metadata` with Name: whois, Description: internet domain
  name and network number directory service, Author: brian d foy,
  License: artistic2.
* `package PerlPowerTools::whois;` inside a block, `our $VERSION`.
* `exit( __PACKAGE__->run(@ARGV) ) unless caller();`
* Constants: `EX_SUCCESS => 0`, `EX_USAGE => 64`, `EX_NOHOST => 68`,
  `EX_SOFTWARE => 70`, `EX_OSERR => 71`.
* Data, as package variables so tests can see them: `%OPTION_HOST`
  (option letter to server), `@WHOISWHERE`, `@REFERRAL_PREFIXES`,
  `@ACTUALLY_ARIN`, `@RIRS`, and constants for the DENIC, DK
  Hostmaster, and Verisign names, `.whois-servers.net`, and the
  `Last update` text.
* `run` catches error objects (a small `PerlPowerTools::whois::Error`
  with `status` and `message`, like bc's) and prints
  `whois: MESSAGE` on the error filehandle. Nothing else exits.

| Subroutine                           | Job                                                                                      |
| ------------------------------------ | ---------------------------------------------------------------------------------------- |
| `run(CLASS, [\%options], ARGS)`      | make the object, call `_run`, turn errors into a message and a status                    |
| `new(CLASS, %args)`                  | the object: port, flags, the RIRs asked so far                                           |
| `_run(ARGS)`                         | process the arguments, pick the server and the recursion setting, look up each name      |
| `process_arguments(ARGS)`            | BSD getopt for `aAbc:fgh:iIklmp:PQrRS`; returns (\%options, @names) or reports the error |
| `usage()`                            | print the usage message, return EX_USAGE                                                 |
| `choose_server(NAME)`                | the `whoiswhere[]` table; returns the server or nothing                                  |
| `server_for(NAME)`                   | `-c`, then the server option, then the environment, then `choose_server`                 |
| `whois(QUERY, HOST, PORT)`           | one lookup: connect, send, read, print, then maybe follow a referral                     |
| `open_connection(HOST, PORT)`        | resolve and connect; returns (FH, CANONICAL_NAME); dies with EX_NOHOST or EX_OSERR       |
| `port_number(PORT)`                  | a number as is, or getservbyname; the default is 43                                      |
| `query_line(QUERY, HOST, CANONICAL)` | the line to send, with CRLF                                                              |
| `find_referral(LINE)`                | (HOST, PORT) from a referral line, or nothing                                            |
| `is_actually_arin(LINE)`             | true for the two `netname:` lines                                                        |
| `next_server(HOST, REFERRAL)`        | the RIR rules and the self-referral check; returns (HOST, PORT) or nothing               |
| `output_fh`, `error_fh`              | `\*STDOUT`, `\*STDERR`; tests override them                                              |
| `output(LIST)`, `error(LIST)`        | print to those; `error` flushes standard output first                                    |

`whois` keeps the comment state (2, 1, 0) for ARIN and RIPE in a
local variable, as whois.c does. It can be a loop over lines that
calls small predicates (`is_nominet_end`, `is_last_update`), so the
order of the checks stays the same as whois.c's.

The tests depend on `run`, `choose_server`, `open_connection`,
`output_fh`, and `error_fh`. Everything else is free to change.

## Options to support

All of the BSD options can be done with core modules on Perl v5.8:
IO::Socket::INET for the connection, `gethostbyname` for the
canonical name, `getservbyname` for service names, and a small
hand-written getopt.

| Item                         | Plan                                                                                       |
| ---------------------------- | ------------------------------------------------------------------------------------------ |
| `-aAbfgiIklmPr`, `-h`        | support; last one wins                                                                     |
| `-c`                         | support; usage error with any server option                                                |
| `-p`                         | support numbers and service names; default 43 (`whois` or `nicname` in the services file)  |
| `-Q`, `-R`, `-S`             | support                                                                                    |
| `-6` (6bone), `-d` (nic.mil) | drop: not BSD options, and those servers are gone                                          |
| old `-p` (APNIC)             | becomes the port, as in BSD; APNIC is `-A`                                                 |
| IPv6 servers                 | IO::Socket::INET is IPv4 only; IO::Socket::IP is core only since v5.20 (see the questions) |
| getaddrinfo error text       | Socket's `getaddrinfo` isn't in v5.8; make our own message (see the questions)             |
| SOCKS                        | leave out (`#ifdef SOCKS` in whois.c, not in the macOS build)                              |

Getopt::Std and Getopt::Long can't make BSD's messages without a
`__WARN__` handler, which PROGRAMMING_STYLE.md says to avoid, so a
30-line getopt that stops at the first non-option and knows that
`c`, `h`, and `p` take arguments is the simplest way.

## Implementation steps

Each step should leave `prove -l t/whois` passing, with the `.todo`
files for the cases it fixes deleted.

1. Skeleton: metadata, package, `run`, `new`, the constants,
   `output_fh`, `error_fh`, `output`, `error`, `usage`, and the POD.
   Fixes `usage_no_args` and `usage_no_name`, and the "loads as a
   modulino" checks.
2. `process_arguments`: the getopt, its two messages, last server
   option wins, `-c` with a server option is a usage error. Fixes
   `bad_option`, `missing_argument`, `country_and_host`,
   `host_and_country`.
3. `open_connection`, `port_number`, and a plain `whois` (send the
   query with CRLF, print the answer as it is, one name after
   another, the EX_OSERR and EX_NOHOST errors). Fixes `basic`,
   `bundled_options`, `multiple_names`, `query_*`,
   `options_stop_at_name`, `last_host_wins`, `named_host_then_h`,
   `empty_response`, `empty_query_with_host`, `as_number_query`,
   `connection_refused`, `numeric_host`, `numeric_host_plain`,
   `bad_service`, `spam_me_query`, `env_option_h_wins`, and
   `named_servers.t` "options that pick a server" and "port".
4. `choose_server`, `server_for`, `WHOIS_SERVER`, `RA_SERVER`, and
   "no default whois server". Fixes `choose_server.t`,
   `no_default_server`, `env_whois_server`, `env_ra_server`,
   `env_whois_server_first` (delete their SKIP `.todo` files only
   now).
5. `query_line`. Fixes `named_servers.t` "queries".
6. Trimming the answer: Nominet, `Last update`, ARIN and RIPE
   comments, all off with `-S`. Fixes `chopspam*`, `nominet_end`,
   `spam_me_chopspam`, `spam_me_nominet`, and
   `named_servers.t` "ARIN and RIPE comments".
7. Referrals: `-Q`, `-R`, the default recursion, `find_referral`, the
   self-referral check, `# HOST` lines. Fixes every `recurse_*` case
   (including `recurse_numeric_plain`),
   `quick_flag`, `no_recursion_with_host`, `env_with_recurse`,
   `chopspam_then_referral`, `spam_me_recurse`, and
   `named_servers.t` "default server".
8. The RIR rules: `is_actually_arin`, the RIRs asked so far, the
   replacement RIR, starting over for each name. Fixes
   `named_servers.t` "referrals between RIRs".
9. Clean up: no `.todo` files left, POD (options, ENVIRONMENT, EXIT
   STATUS), `t/910.meta.t`
   and `t/990.pod.t`, MANIFEST entries, a run under Perl v5.8, and a
   run on Windows.

## Open questions

1. The default port: FreeBSD uses the service `whois` (whois.1 says
   port 43). The Windows and macOS services files call port 43
   `nicname` with the alias `whois`, and some systems may lack both.
   Should the program look up `whois` and fall back to 43?
2. IPv6: FreeBSD tries every address getaddrinfo gives it. Should the
   new program use IO::Socket::IP when it can load it, and fall back
   to IO::Socket::INET (IPv4 only) on older perls?
3. Errors: the tests expect FreeBSD's gai_strerror text for a bad
   service (`bad_service`), which the program can write as a fixed
   string, but Perl v5.8 can't tell which EAI_* error it was the way
   getaddrinfo does. Is a fixed `Name does not resolve` for every bad
   host and `Service was not recognized for socket type` for every bad
   port good enough? Should the program add `: ERRNO_TEXT` the way
   `err()` does, even though it's noise? And a refused connection
   says `Operation timed out`, as FreeBSD does; keep that?
4. Breaking changes: the old `-p` (APNIC) becomes the port, `-d` and
   `-6` go away, and the default goes from `whois.internic.net` to
   IANA with referrals. Is that fine, or does anything depend on the
   old options?
5. Output bytes: BSD prints the server's CRLF as it is. Should the new
   program `binmode` standard output so Windows doesn't turn that into
   CR CR LF? The tests accept both.
6. Is overriding `open_connection` in a subclass a good enough test
   hook, or should `run`'s options hash take a host map instead?
7. Is the `SKIP` prefix in a `.todo` file a good way to keep a TODO
   case off the network, or should those cases wait until the
   program has `-p`?
8. MANIFEST: it doesn't list the new test files (it seems out of date
   for `t/` anyway, for example `t/bc`). Add them now or with the
   rewrite?
