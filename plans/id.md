# Reimplementation plan for bin/id

The current `bin/id` (Theo Van Dinter, 2004) has an empty `License:`
field, so it will be replaced by a new implementation by brian d foy
under `artistic2`, in the style of `bin/bc`. This plan covers what
FreeBSD `id` does, where the current program differs, and how to build
the new one in small, tested steps.

FreeBSD is the reference. Where macOS differs, the tests and this plan
follow FreeBSD (see "macOS differs" below).

## Sources

There is no FreeBSD `id` to run here, so the FreeBSD behavior comes
from reading the source:

| File                         | Revision (freebsd-src)                                  |
| ---------------------------- | ------------------------------------------------------- |
| `usr.bin/id/id.c`            | `92a533ed1d3c81a772815f90cc9aff9237a4429c` (2025-11-02) |
| `usr.bin/id/id.1`            | `e09104dfb76a36b65a64bd315bd1520941c4beed` (2026-04-28) |
| `usr.bin/id/Makefile`        | main, read with the commits above                       |
| `share/mk/src.opts.mk`       | main; `AUDIT` is in `__DEFAULT_YES_OPTIONS`             |
| `lib/libc/stdlib/getopt.c`   | main; `"%s: illegal option -- %c\n"`                    |
| `lib/libc/gen/setprogname.c` | main; `__progname` is the basename                      |

The `id.c` commit is "id: Fix WITHOUT_AUDIT build", which follows
`f41b1eb6` "id: Add -d and -s options" (2025-10-28). The `id.1` commit
adds groups(7); the man page's own `.Dd` is April 19, 2026.

Where FreeBSD and macOS agree, the behavior was also checked by running
macOS `/usr/bin/id` (Apple `shell_cmds`, `@(#)id.c 8.2 (Berkeley)
2/16/94`) on Darwin 24.6.0.

### Which expectations came from source only

| Expectation                                                      | Tests                                     |
| ---------------------------------------------------------------- | ----------------------------------------- |
| The usage text, including the `-A`, `-M`, `-c`, `-d`, `-s` lines | `usage.t`, every case                     |
| `-F` is an illegal option                                        | `usage.t` `-F`                            |
| `-c`, `-A`, `-M` with a user argument are usage errors           | `usage.t`                                 |
| `-d` and `-s` count against the other options and each other     | `usage.t` `-ds`, `-du`, `-sG`, `-dp root` |
| `-d -n` and `-s -r` are usage errors                             | `usage.t`                                 |
| `-d` and `-s` output, with and without a user                    | `process.t`, `user.t`                     |
| `-d` and `-s` with an unknown user say "no such user"            | `user.t`                                  |
| The process's groups come from `getgroups(2)`                    | `process.t` default, `-G`, `-p`           |

Everything else was in both the FreeBSD source and the macOS output.

## FreeBSD behavior

### Synopsis (usage() verbatim, default build)

    usage: id [user]
           id -A
           id -G [-n] [user]
           id -M
           id -P [user]
           id -c
           id -d [user]
           id -g [-nr] [user]
           id -p [user]
           id -s [user]
           id -u [-nr] [user]

The `-A` line is there only with `USE_BSM_AUDIT`, which the Makefile
sets unless the system is built `WITHOUT_AUDIT`. AUDIT defaults to yes.

### Options

The getopt string is `AGMPacdgnprsu`.

| Option | Meaning                                                                    |
| ------ | -------------------------------------------------------------------------- |
| (none) | `uid=N(name) gid=N(name) [euid=] [egid=] groups=N(name),...`               |
| `-A`   | the process's audit info; no user allowed                                  |
| `-a`   | ignored                                                                    |
| `-c`   | the process's login class (`getloginclass`); no user allowed               |
| `-d`   | the home directory of the real uid or the user                             |
| `-G`   | group IDs on one line, separated by spaces                                 |
| `-g`   | effective group ID (real with `-r`)                                        |
| `-M`   | the process's MAC label; no user allowed                                   |
| `-n`   | names instead of numbers for `-G`, `-g`, and `-u`                          |
| `-P`   | the passwd line, `name:passwd:uid:gid:class:change:expire:gecos:dir:shell` |
| `-p`   | human-readable, one `label<TAB>value` per line                             |
| `-r`   | real instead of effective ID for `-g` and `-u`                             |
| `-s`   | the shell of the real uid or the user                                      |
| `-u`   | effective user ID (real with `-r`)                                         |

### Exit status

`id.1` has only `.Ex -std` (0 on success, more than 0 on error). Every
error path in `id.c` exits with 1.

| Status | When                                                                          |
| ------ | ----------------------------------------------------------------------------- |
| 0      | success                                                                       |
| 1      | usage error, after `id: illegal option -- x` for an unknown option            |
| 1      | unknown user: `id: NAME: no such user` (`errx`)                               |
| 1      | `-p` with no user when `getlogin()` fails: `id: getlogin: ERROR` (`err`)      |
| 1      | `-P`, `-d`, `-s` with no passwd entry for the real uid: `id: getpwuid: ERROR` |
| 1      | `-c` when `getloginclass` fails: `id: loginclass: ERROR`                      |

### Edge cases

* Option checking (`main`), all before the user lookup, so
  `id -ug nosuchuser` is a usage error, not "no such user":
  * `-c`, `-A`, or `-M` with a user argument is a usage error.
  * `combo` counts `-A -G -M -P -g -p -u`. `combo + -d + -s > 1` is a
    usage error, so `-d -s`, `-d -u`, and `-s -G` are errors.
  * `combo == 0` with `-n` or `-r` is a usage error, so `id -n`,
    `id -r`, and `id -d -n` fail, but `id -p -n` and `id -P -r` are fine
    and the extra option does nothing.
  * `-c` is not in `combo`, so `-c -u` passes the checks, and `-c` wins
    because main tests it first.
* Dispatch order: `-A`, `-c`, `-g`, `-u`, `-d`, `-G`, `-M`, `-P`, `-p`,
  `-s`, then the default format.
* Options stop at the first non-option, and only the first argument is
  used. `id root daemon` is `id root`, and `id -u root -n` prints `0`.
* `who()` tries `getpwnam` first, then `getpwuid` if the whole
  argument is a decimal number (`strtol`). Otherwise it fails with
  `id: NAME: no such user`. The empty string gives `id: : no such user`.
* Default format with no user: `uid` is the real uid and `gid` the real
  gid. ` euid=` follows `gid=` when the effective uid differs, then
  ` egid=` when the effective gid differs. Each `(name)` is left off
  when there is no name. The groups are `getgroups(2)` in its order,
  skipping a group equal to the one just before it. ` groups=` appears
  only when at least one group prints.
* Default format with a user: no `euid` or `egid`. The groups come from
  `getgrouplist(pw_name, pw_gid)`, with the primary group first.
* `-G` uses the same two group lists. `id.1` says the order is "in no
  particular order". With `-n`, a group with no name prints as its
  number.
* `-g` and `-u` with a user print `pw_gid` or `pw_uid`; `-r` does
  nothing then.
* `-p` with a user prints `uid<TAB>name` and `groups<TAB>names`. With no
  user, it needs `getlogin()`. It prints `login<TAB>NAME` only when that
  differs from the real uid's name, then `uid`, then `euid` if it
  differs from the real uid, then `rgid` if the real and effective gids
  differ, then `groups`. There is no `egid` line.
* With no user, `-P`, `-d`, and `-s` all use `getpwuid(getuid())`, the
  real uid.

## macOS differs

macOS `/usr/bin/id` comes from an older FreeBSD `id.c`. The tests do
not follow macOS where it differs:

* Its getopt string is `AFPGagnpru`. It has `-F` (`pw_gecos`), and it
  lacks `-M`, `-c`, `-d`, and `-s`, which are illegal options there.
* Its usage text has an `id -F [user]` line, and an empty line where
  `-M` would be. It has no `-c`, `-d`, or `-s` lines.
* It counts `-F` in its combination check instead of `-M`, and it allows
  a user with `-F`.
* It gets every group list from `getgrouplist_2`, even for the running
  process. That list follows nested directory groups, so it can be
  longer than `getgroups` or `getgrent` show. (`getgroups` on macOS
  stops at 16 groups.)
* It reports a failure to write to stdout as `id: stdout: ERROR`.
* Its `-A` always uses the extended `getaudit_addr` form.

## Gaps in the current bin/id

Each gap has TODO tests in `t/id/`.

| Gap                                                                   | Tests                                                      |
| --------------------------------------------------------------------- | ---------------------------------------------------------- |
| Groups go through a hash, so their order is random                    | `process.t` default, `-G`, `-p`; `user.t` group lists      |
| No `-P`                                                               | `process.t` `-P`; `user.t` `-P`; `usage.t` `-pP` etc.      |
| No `-d` or `-s`                                                       | `process.t` and `user.t` `-d and -s`; `usage.t` `-ds` etc. |
| No `-A`, `-M`, or `-c`, so they are not usage errors with a user      | `usage.t` `-A root`, `-M root`, `-c root`, `-AG`, `-Mu`    |
| `-n` or `-r` alone is accepted instead of a usage error               | `usage.t` `-n`, `-r`, `-nr`, `-n root`                     |
| Usage goes to stdout through `pod2usage` with a different text        | `usage.t` every case                                       |
| Conflicts print an extra "Choose only one of" line                    | `usage.t` `-ug`, `-Gp`, etc.                               |
| Unknown option says "Unknown option: x", not "illegal option -- x"    | `usage.t` `-x`, `-y`, `-F`                                 |
| Extra arguments are a usage error instead of being ignored            | `user.t` `root daemon`, `-u root daemon`, `-u root -n`     |
| "No such user" instead of "no such user"                              | `user.t` no such user                                      |
| `-p` separates labels with a space instead of a tab                   | `process.t` `-p`; `user.t` `-p root`                       |
| `-p` always prints `rgid`, even with a user or equal gids             | `process.t` `-p`; `user.t` `-p root`                       |
| Default format puts `euid=` before `gid=`                             | `process.t` default (only when euid differs)               |
| `-p` with no `getlogin` says "getlogin failed", not `getlogin: ERROR` | not tested (needs a session without a login)               |

## Proposed structure

Follow `bin/bc`:

* Metadata: `Author: brian d foy`, `License: artistic2`.
* `package PerlPowerTools::id;` in a block, `our $VERSION`.
* Exit constants: `EX_SUCCESS => 0`, `EX_FAILURE => 1`, `EX_USAGE => 1`
  (FreeBSD uses 1 for usage errors too, but the name says why).
* `exit( __PACKAGE__->run(@ARGV) ) unless caller();`
* `run( [\%options], @args )`: builds the object with `new`, calls
  `_run` in an `eval`, and turns a caught error into a message on
  stderr and a status. Nothing calls `exit` except the modulino line.
* `new(%args)`: program name (`basename $0`, default `id`), and
  overridable sources for every system value so tests can fake a
  setuid process, a group without a name, or a missing `getlogin`.

### Subroutines

| Subroutine                                 | Job                                                                    |
| ------------------------------------------ | ---------------------------------------------------------------------- |
| `run`                                      | entry point; returns the exit status                                   |
| `new`                                      | constructor; holds options and overrides                               |
| `_run`                                     | process arguments, check combinations, look up user, dispatch          |
| `process_arguments`                        | `Getopt::Long::Parser`, configured as in `bc` (see below)              |
| `check_options`                            | FreeBSD's combination rules; returns a usage error or nothing          |
| `who`                                      | `getpwnam`, then `getpwuid` for an all-digit argument, else error      |
| `id_print`                                 | the default format                                                     |
| `group`                                    | `-G`, with or without `-n`                                             |
| `pretty`                                   | `-p`                                                                   |
| `pline`                                    | `-P`                                                                   |
| `dir`, `shell`                             | `-d` and `-s`                                                          |
| `auditid`, `maclabel`, `loginclass`        | `-A`, `-M`, `-c`; see "Which options to support"                       |
| `user_id`, `group_id`                      | `-u` and `-g`, with `-n` and `-r`                                      |
| `process_groups`                           | `getgroups` list: `$(` after its first number                          |
| `user_groups`                              | `getgrouplist` emulation: primary gid, then `getgrent` members, unique |
| `user_name`, `group_name`                  | `getpwuid`/`getgrgid` name or `undef`                                  |
| `real_uid`, `effective_uid`                | `$<` and `$>`, overridable                                             |
| `real_gid`, `effective_gid`                | first numbers of `$(` and `$)`, overridable                            |
| `login`                                    | `getlogin`, overridable                                                |
| `output`, `error`, `output_fh`, `error_fh` | as in `bc`                                                             |
| `usage`                                    | FreeBSD's usage text on stderr; returns `EX_USAGE`                     |

`id_print`, `group`, and `pretty` should share one "unique adjacent"
helper for the `getgroups` list, the same as FreeBSD's `lastgid` loop.

`process_arguments` uses `Getopt::Long::Parser` (`GetOptionsFromArray`
is not in Perl 5.8's Getopt::Long) with `bundling no_ignore_case
require_order no_auto_abbrev`, `local @ARGV`, and a local `__WARN__`
handler that only collects Getopt's messages, as `bc` does.
`require_order` gives getopt's stop at the first non-option.

## Which options to support

| Option | Decision         | Reason                                                          |
| ------ | ---------------- | --------------------------------------------------------------- |
| `-G`   | support          | FreeBSD                                                         |
| `-g`   | support          | FreeBSD                                                         |
| `-n`   | support          | FreeBSD                                                         |
| `-P`   | support          | FreeBSD; Perl's `getpw*` give class, change, and expire on BSD  |
| `-p`   | support          | FreeBSD; `getlogin` is core                                     |
| `-r`   | support          | FreeBSD                                                         |
| `-u`   | support          | FreeBSD                                                         |
| `-a`   | support          | FreeBSD accepts and ignores it                                  |
| `-d`   | support          | FreeBSD; `pw_dir` from `getpwuid`/`getpwnam`                    |
| `-s`   | support          | FreeBSD; `pw_shell` from `getpwuid`/`getpwnam`                  |
| `-A`   | parse, then fail | needs `getaudit_addr(2)`, which core Perl cannot call           |
| `-M`   | parse, then fail | needs the MAC framework (`mac_get_proc`), not in core Perl      |
| `-c`   | parse, then fail | needs `getloginclass(2)`; `pw_class` is not the process's class |
| `-F`   | leave out        | macOS only; FreeBSD calls it an illegal option                  |

"Parse, then fail" keeps FreeBSD's usage text and combination rules
exactly (the tests require both): the option is accepted, the checks
for a user argument and `combo` apply, and then it fails at run time
with exit 1, the way FreeBSD does when the system call fails (for
`-c`, FreeBSD's message would be `id: loginclass: ERROR`). The other
choice is to drop them, which would change the usage text and make
`-c root` an illegal option instead of a usage error.

Core Perl 5.8 has no `getgrouplist`. The plan emulates it with
`getgrent`, which is how FreeBSD's libc finds the member groups. It
misses groups that an NSS backend will not enumerate. For the running
process, `$(` gives the real `getgroups(2)` list, so that case matches
FreeBSD exactly.

## Implementation steps

Each step should leave `prove -l t/id` passing, with fewer TODOs.

1. Skeleton: metadata, package, constants, modulino line, `run`, `new`,
   `output`/`error`, POD with NAME, SYNOPSIS, OPTIONS, EXIT STATUS,
   AUTHOR, LICENSE. Default format only, no user, groups from `$(` in
   order with adjacent duplicates skipped. Removes the order TODO for
   `id`, `id -a`, `id --`.
2. `process_arguments` with the full getopt string `AGMPacdgnprsu`,
   `check_options`, and `usage` with FreeBSD's text on stderr, plus
   `id: illegal option -- x`. Clears `usage.t`.
3. `-u` and `-g` with `-n` and `-r`, no user.
4. `-G` and `-G -n`, no user. Clears the `-G` order TODOs.
5. `who` and the user forms of the default format, `-u`, `-g`, `-G`,
   with `user_groups` (primary first, unique). Extra arguments ignored.
   Clears the `user.t` order, second-argument, and error-message TODOs.
6. `-d` and `-s`, with and without a user.
7. `-p` for both cases, with tabs, the right `login`/`euid`/`rgid`
   lines, and `id: getlogin: ERROR` when `getlogin` fails.
8. `-P` (`pline`), mapping Perl's `$quota`, `$comment`, and `$expire`
   to change, class, and expire where Config's `d_pwchange`,
   `d_pwclass`, and `d_pwexpire` say they exist, else `0`, empty, `0`.
   Clears the last TODOs.
9. `-A`, `-M`, and `-c` run-time failures, once their messages are
   decided.
10. Modulino-level tests that use `new` overrides for what the system
    tests cannot reach: euid and egid that differ, a uid or gid with no
    name (`-n` falls back to the number), an empty group list (no
    ` groups=`), `getlogin` failing, no passwd entry for the real uid.
11. Windows: decide the behavior (see open questions), add it, and add
    tests for it.
12. Add the `t/id` test files to `MANIFEST`, and make sure
    `t/910.meta.t` and `t/990.pod.t` pass.

## Open questions

1. `-A`, `-M`, and `-c`: parse them and fail at run time (keeps
   FreeBSD's usage text and rules, which the tests expect), or leave
   them out? If they fail, what message? FreeBSD's would include a
   `strerror` text, such as `id: loginclass: Function not implemented`.
2. Should the usage text keep the `id -A` line? FreeBSD prints it only
   when built with audit, which is the default, so the tests expect it.
3. On Windows, `getpwuid` and friends die as unimplemented. Should `id`
   print an error such as `id: not supported on this platform` and exit
   1, or use `Win32::LoginName` (built into Windows Perl) for a partial
   answer?
4. For `-P` on systems without class, change, or expire, is an empty
   class and `0` for the times right?
5. Should `id` honor FreeBSD's `groups` and `whoami` personalities from
   `argv[0]`? PerlPowerTools has no separate `groups` or `whoami`.
