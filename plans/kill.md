# Reimplementation plan for kill

The current bin/kill has an empty License in its metadata, so it gets
a new implementation by brian d foy under artistic2, built like bin/bc.
This plan covers the behavior to match, where bin/kill differs, how the
signal table comes from the running system, Windows, and the order of
work.

The tests are already in place. t/kill/files.t runs the cases in
t/data/kill, and t/kill/windows.t has the Windows cases. Every case
that bin/kill gets wrong has a NAME.todo file or a `$TODO`. Each
implementation step below should remove some of those.

## Sources

The reference is FreeBSD. macOS is the only BSD here to run, so it
supplied the captured output where it agrees with FreeBSD.

| Source                                  | Revision                                                                                |
| --------------------------------------- | --------------------------------------------------------------------------------------- |
| FreeBSD `bin/kill/kill.c`               | `3ef02a3d2e853766916a4f80e40ad8ba134b0363`, 2025-06-20, "kill: Fix support for kill -0" |
| FreeBSD `bin/kill/kill.1`               | `d6c2d4fe975c70975bdc6bec76d044408f6dcb8c`, 2025-01-19                                  |
| FreeBSD `lib/libc/gen/sig2str.c`        | `b0334450aa527ccbac7a3c37d1ba75ef96c7be91`, 2025-05-18 (`str2sig`, `sig2str`)           |
| FreeBSD `lib/libc/gen/siglist.c`        | main, read 2026-12-11 (`sys_signame`)                                                   |
| FreeBSD `sys/sys/signal.h`              | main, read 2026-12-11 (`NSIG` 32, `SIGRTMIN` 65, `SIGRTMAX` 126)                        |
| Apple `shell_cmds/kill/kill.c`          | main, read 2026-12-11                                                                   |
| `/bin/kill` on macOS 15.7.9             | shell_cmds-326, which supplied the captured output                                      |
| perl `win32/win32.c`, `win32/config.gc` | blead, read 2026-12-11 (`win32_kill`, Windows `sig_name`)                               |
| perlport, perlfork, perl5100delta       | perldoc.perl.org, read 2026-12-11                                                       |

### Captured or derived

Most cases in t/data/kill were captured from macOS /bin/kill, because
macOS and FreeBSD agree on them. My capture script checked each one's
expanded template against the binary. These ten have a NAME.derived
file instead. Their expected output was worked out from the FreeBSD
source, either because macOS differs or because macOS lacks the
signals (it has no realtime range):

| Case               | Follows                                                                 |
| ------------------ | ----------------------------------------------------------------------- |
| `list_bad_number`  | kill.c: `errx(2, "invalid signal number: %s", ...)`                     |
| `list_unnamed`     | sig2str: an unnamed number below `SIGRTMIN` prints as the number        |
| `list_rtmin`       | sig2str: `SIGRTMIN` prints as `RTMIN`                                   |
| `list_rtmin_plus`  | sig2str: the lower half of the realtime range prints as `RTMIN+n`       |
| `list_rtmax_minus` | sig2str: the upper half prints as `RTMAX-n`                             |
| `name_sig_number`  | str2sig drops a `SIG` prefix before reading a number, so `-SIG9` is 9   |
| `number_bad`       | `-9x` goes to str2sig, which fails, so it's an unknown signal           |
| `number_too_big`   | str2sig rejects numbers past the largest signal: unknown signal, exit 2 |
| `s_number`         | `-s` goes to str2sig, which takes numbers                               |
| `s_rtmin_plus`     | str2sig takes `RTMIN+n` and `RTMAX-n`                                   |

The four `list_r*`/`list_unnamed` cases and `s_rtmin_plus` skip on
macOS, which has no such signals. They run on Linux.

## FreeBSD behavior

### Synopsis

    kill [-s signal_name] pid ...
    kill -l [exit_status]
    kill -signal_name pid ...
    kill -signal_number pid ...

kill doesn't use getopt(3). `main` looks only at the first argument,
then at most one more for `-s`, then skips one `--`. Everything after
that is a process ID.

### Options

| Form        | Behavior                                                                            |
| ----------- | ----------------------------------------------------------------------------------- |
| (none)      | send TERM                                                                           |
| `-s SIG`    | send SIG, read by `str2sig`; a literal `0` is signal 0                              |
| `-SIG`      | the same, for any first argument that starts with one `-`                           |
| `-l`        | list the named signals on two lines                                                 |
| `-l STATUS` | print the name for STATUS, less 128 if it's 128 or more, by `sig2str`               |
| `--`        | skipped once, after any signal option; it's how to give a negative process group ID |

`str2sig` (sig2str.c) reads a signal argument this way, in order:

1. Drop a leading `SIG`, in any case.
2. `RTMIN`, `RTMAX`, `RTMIN+n`, and `RTMAX-n`, in any case, if the
   result is in the realtime range. `+0` and `-0` are rejected.
3. If it starts with a digit, a whole decimal number from 1 to
   `SIGRTMAX`, so `009` is 9 and `9x` falls through.
4. A name in `sys_signame`, ignoring case. These are the listed names
   only, so aliases such as `IOT` and `CLD` are unknown.

Anything else is an unknown signal. Messages echo the argument as
given, without uppercasing it and without the leading `-`.

`sig2str` turns a number into the text that `-l STATUS` prints. 0 and
anything past `SIGRTMAX` fail, and kill reports an unknown signal. A
named signal prints its `sys_signame` name. An unnamed number below
`SIGRTMIN` prints as the number. The realtime range prints as `RTMIN`,
`RTMIN+n` up to the middle, `RTMAX-n` after it, and `RTMAX`.

### Exit status

| Status | When                                                                                  |
| ------ | ------------------------------------------------------------------------------------- |
| 0      | every kill(2) call worked, or `-l` printed what it was asked for                      |
| 1      | at least one kill(2) call failed; kill still tries every process ID                   |
| 2      | usage error, unknown signal, invalid signal number, or illegal process ID, right away |

### Messages

All messages go to standard error, and all but usage start with `kill: `.

| Situation                       | Message                                                        | Exit |
| ------------------------------- | -------------------------------------------------------------- | ---- |
| no arguments, no process ID     | the four-line usage                                            | 2    |
| `-l` with a non-digit or 2 args | the four-line usage                                            | 2    |
| `-s` with nothing after it      | `kill: option requires an argument -- s`, then usage           | 2    |
| unknown signal                  | `kill: unknown signal SIG; valid signals:`, then the `-l` list | 2    |
| `-l` with junk after the number | `kill: invalid signal number: 9x`                              | 2    |
| bad process ID                  | `kill: illegal process id: abc`                                | 2    |
| kill(2) fails                   | `kill: ARG: strerror`, with ARG exactly as given               | 1    |

### Edge cases

* Process IDs are read with strtol(3) and must fit in a `pid_t`, so
  leading space and a `+` or `-` sign are fine, but trailing space,
  trailing junk, an empty string, and 99999999999 are illegal (cases
  `pid_*`).
* An illegal process ID stops kill right away, so earlier IDs have
  already been signaled and later ones never are (`mixed_illegal`). A
  kill(2) failure doesn't stop it (`mixed_nonexistent`).
* A second signal option is a process ID: `kill -HUP -INT PID` says
  `illegal process id: -INT` (`name_twice`).
* A lone `-` is an unknown signal with an empty name (`lone_dash`).
* `--` skipping is a two-character prefix match, so `--foo` is skipped
  too (`double_dash_word`).
* There is no `-n` option. `-n 9` is the unknown signal `n`
  (`n_option`).
* `-0` and `-s 0` send signal 0, which only checks the process exists
  (`number_zero`, `s_zero`). `-l 0` and `-l 128` are unknown signals
  (`list_zero`, `list_128`).
* Process ID 0 and negative IDs signal process groups. The tests never
  use 0 or -1, and use `-- -99999999` only because no such group exists.

## The signal table, at run time

The new bin/kill has no static signal table. It builds one at run time
from `%Config` (`sig_name` and `sig_num`), which says what the running
perl knows about the system. FreeBSD's ideas map onto it like this:

| FreeBSD                        | From `%Config`                                                                                     |
| ------------------------------ | -------------------------------------------------------------------------------------------------- |
| a number's name                | the first name `%Config` gives that number; later ones (`IOT`, `CLD`, `POLL`, `BREAK`) are aliases |
| `sys_signame`, `1..sys_nsig-1` | the *listed* numbers: 1 to the largest, leaving out `NUMnn` names and the realtime range           |
| `SIGRTMIN`, `SIGRTMAX`         | the numbers for the names `RTMIN` and `RTMAX`, if `%Config` has them                               |
| `SIGRTMAX` as the upper limit  | the largest number in `sig_num`                                                                    |
| an unnamed number              | a number whose first name is a `NUMnn` that perl made up, or which has no name at all              |

From that:

* **`-l`** prints the listed names, separated by spaces. A newline
  follows the int((K+1)/2)th name of K and the last one. With no gaps
  that is FreeBSD's newline after `NSIG/2` and `NSIG-1`. On macOS this
  is exactly `/bin/kill -l` (t/data/kill/signal_list.darwin.txt, which
  is checked only on darwin), and it's also FreeBSD's list, since
  `sys_signame` has the same 31 names.
* **Name lookup** follows `str2sig`: drop `SIG`, try the realtime
  forms if there's a realtime range, then a whole number from 1 to the
  largest, then the listed names ignoring case. Aliases and `NUMnn`
  names aren't names, as in FreeBSD.
* **`-l N`** follows `sig2str`: subtract 128 if N is 128 or more. 0,
  or anything past the largest number, is an unknown signal. A listed
  number prints its name, the realtime range prints `RTMIN`,
  `RTMIN+n`, `RTMAX-n`, or `RTMAX`, and anything else prints the
  number.
* **Range checks**: a signal number must be 1 to the largest (or the
  literal `0`). Anything past that is an unknown signal with exit 2
  before any process is touched (`number_too_big`).
* **Sending**: always give Perl's `kill` the number, never a name.
  That sidesteps Perl's own name parsing. It also avoids the negative
  signal or `-NAME` forms, which make Perl signal process groups, or
  process trees on Windows.

The tests use the same derivation (t/kill/kill_signals.pl). Every
signal name and number in the case files is a placeholder, such as
`{NUM:KILL}`, `{NAME:HUP}`, `{STATUS:TERM}`, `{TOO_BIG}`, or `{ALIAS}`,
filled in from `%Config` at run time. t/kill/files.t also checks that
`%Config` agrees with `POSIX::SIGHUP` and the like where POSIX has
them.

## macOS differs

macOS /bin/kill is FreeBSD's older kill.c with Apple's own name lookup
instead of libc `str2sig`/`sig2str`. Where they differ the tests follow
FreeBSD:

| Input                | FreeBSD                             | macOS                                   |
| -------------------- | ----------------------------------- | --------------------------------------- |
| `-l 9x`              | `invalid signal number: 9x`         | `illegal signal number: 9x`             |
| `-9x PID`            | `unknown signal 9x` and the list    | `illegal signal number: 9x`             |
| `-s 9 PID`           | sends 9                             | `unknown signal 9` and the list, exit 2 |
| `-SIG9 PID`          | sends 9                             | `unknown signal SIG9` and the list      |
| `-32 PID` (past max) | `unknown signal 32` and the list, 2 | sends 32; kill(2) EINVAL, exit 1        |
| `RTMIN+n`, `-l 65`   | realtime names                      | no realtime signals                     |

They agree on the usage text, the other message formats, `-l` output,
and the exit statuses everywhere else.

## Gaps in the current bin/kill

Each gap names the cases whose `.todo` file it causes (48 in all).

| Gap                                                                | TODO cases                                                                                                                                                                                                                                                      |
| ------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| usage on stdout, with `$0`, in its own form, exit 1                | `usage_no_args`                                                                                                                                                                                                                                                 |
| no process ID dies with `No PIDs specified.` and exit 255          | `name_no_pid`, `s_no_pid`                                                                                                                                                                                                                                       |
| messages start with the full `$0` instead of `kill`                | `pid_nonexistent`, `pids_nonexistent`, `mixed_nonexistent`                                                                                                                                                                                                      |
| `-l` prints a numbered 8-column table that includes aliases        | `list`                                                                                                                                                                                                                                                          |
| `-l` ignores its argument                                          | `list_number`, `list_exit_status`, `list_exit_status_int`, `list_leading_zeros`, `list_zero`, `list_128`, `list_too_big`, `list_bad_number`, `list_unnamed`, `list_rtmin`, `list_rtmin_plus`, `list_rtmax_minus`, `list_name`, `list_negative`, `list_two_args` |
| unknown signal on stdout, uppercased, own wording, exit 1          | `s_unknown`, `name_unknown`, `n_option`, `number_bad`, `number_too_big`                                                                                                                                                                                         |
| signal arguments aren't read like `str2sig`                        | `s_number`, `name_sig_number`, `s_rtmin_plus`                                                                                                                                                                                                                   |
| `-s` with no argument looks up an empty name                       | `s_missing_arg`                                                                                                                                                                                                                                                 |
| `-s 0` is an unknown signal                                        | `s_zero`                                                                                                                                                                                                                                                        |
| `%Config` aliases such as `IOT` are accepted                       | `s_alias`                                                                                                                                                                                                                                                       |
| a lone `-` is a bad process ID                                     | `lone_dash`                                                                                                                                                                                                                                                     |
| `--` is read as the signal name `-`                                | `double_dash`, `double_dash_no_pid`, `double_dash_word`, `name_double_dash`, `pid_negative_group`                                                                                                                                                               |
| bad process ID is `failed to parse argument`, exit 1               | `pid_empty`, `pid_letters`, `pid_trailing_junk`, `pid_trailing_space`, `mixed_illegal`, `name_twice`                                                                                                                                                            |
| process IDs aren't read like strtol, so space and `+` are rejected | `pid_leading_space`, `pid_plus_sign`                                                                                                                                                                                                                            |
| no `pid_t` range check                                             | `pid_overflow`                                                                                                                                                                                                                                                  |

The cases that pass now are TERM by default and the plain forms of
`-s NAME`, `-NAME`, and `-NUM`. t/kill/windows.t has four more TODOs:
the `$0` prefix, `-s 0`, `--`, and the unknown-signal format.

## Proposed structure

Follow bin/bc:

* Metadata: `Author: brian d foy`, `License: artistic2`.
* `package PerlPowerTools::kill;` in a block, with `our $VERSION = '0.001';`.
* `exit( __PACKAGE__->run(@ARGV) ) unless caller();`
* `run` takes an optional leading hash reference of options for
  `new`, calls `_run`, and returns the exit status. Nothing below
  `run` calls `exit`.
* `new` sets the program name (`kill`, what BSD prints, from `basename
  $0` per PROGRAMMING_STYLE), output and error filehandles (so
  in-process tests can capture them), and the signal table, which it
  builds from `%Config`. A test can pass its own table to `new` to try
  another system's signals.

### Exit constants

| Constant     | Value | Use                                                        |
| ------------ | ----- | ---------------------------------------------------------- |
| `EX_SUCCESS` | 0     | everything worked                                          |
| `EX_FAILURE` | 1     | at least one kill(2) failed                                |
| `EX_USAGE`   | 2     | usage, unknown signal, invalid signal number or process ID |

### Option processing

**Decided:** use Getopt::Long, as PROGRAMMING_STYLE.md says. `-HUP`
and `-9` aren't options getopt can describe, so special-case code
handles any first argument that starts with one `-` and isn't `-l` or
`-s`. Getopt gets a first `-l` or `-s`, and each option's handler stops
it with `die "!FINISH"`, so it reads only one option, as kill.c does.
The FreeBSD messages and exit statuses stay the same.

### Subroutines

| Subroutine           | Job                                                                                       |
| -------------------- | ----------------------------------------------------------------------------------------- |
| `run`, `new`, `_run` | as in bc; `_run` dispatches to list mode or send mode                                     |
| `signal_table`       | canonical names, listed numbers, largest number, and realtime range from `%Config`        |
| `signal_list`        | the `-l` text from the listed names                                                       |
| `str2sig`            | signal argument to number, by FreeBSD's rules, or undef                                   |
| `sig2str`            | number to `-l N` text, by FreeBSD's rules, or undef                                       |
| `list_signals`       | `-l` with zero or one argument, including the 128 offset and its errors                   |
| `parse_signal`       | `-s SIG`, `-SIG`, and the literal `0`; returns the number or reports the error            |
| `parse_pid`          | strtol rules: `/\A\s*[+-]?[0-9]+\z/` and the `pid_t` range; undef if illegal              |
| `send_signals`       | one Perl `kill` per process ID, with a numeric signal; report failures, return the status |
| `usage`              | the four-line BSD usage on stderr; returns `EX_USAGE`                                     |
| `unknown_signal`     | BSD's `nosig`: message and list on stderr; returns `EX_USAGE`                             |
| `error`              | print `kill: MESSAGE` on stderr                                                           |

Perl details that matter in `send_signals`:

* Call `kill` once per process ID, since it returns only a count.
* Perl passes a number it has no name for straight to kill(2), so
  unnamed numbers such as Linux's 32 still work.
* Use the numified process ID (`" 12"` and `"+12"` become 12) but print
  the argument as given.

## Windows

### What Perl's kill does there

Perl's `kill` on Windows is `win32_kill` in win32/win32.c. It doesn't
deliver signals:

| Signal                   | What `win32_kill` does                                                        |
| ------------------------ | ----------------------------------------------------------------------------- |
| 0                        | true if `OpenProcess(PROCESS_TERMINATE)` works; no liveness check beyond that |
| 2 (INT)                  | `GenerateConsoleCtrlEvent(CTRL_C_EVENT, pid)`                                 |
| 15 (TERM), 21 (BREAK)    | `GenerateConsoleCtrlEvent(CTRL_BREAK_EVENT, pid)`                             |
| 9 (KILL) and every other | `TerminateProcess(handle, sig)`: the process exits with the signal number     |
| negative                 | the same, for the process and all its descendants (5.10.0 and later)          |

A negative process ID means a pseudo-process from fork emulation in
the calling perl (threaded builds only), not a process group. Every
failure sets `$!` to EINVAL, never ESRCH. That includes a missing
process, no access, and a console event that fails. The console
events reach only a process group that shares kill's console, so
`kill PID` (TERM) often fails with EINVAL for a process started some
other way.

### What %Config says

win32/config.gc (blead) has:

    sig_name='ZERO HUP INT QUIT ILL NUM05 NUM06 NUM07 FPE KILL NUM10 SEGV NUM12 PIPE ALRM TERM NUM16 NUM17 NUM18 NUM19 CHLD BREAK ABRT STOP NUM24 CONT CLD'
    sig_num='0 1 2 21 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 20'

So the largest number is 25, there's no realtime range, QUIT and BREAK
are both 21 (BREAK is the alias), CHLD and CLD are both 20, and 3 has
no name at all. By the run-time rules above, `kill -l` would print
(derived from config.gc, not run):

    HUP INT ILL FPE KILL SEGV PIPE
    ALRM TERM CHLD QUIT ABRT STOP CONT

### What's in core

| Module or feature | In core on Windows                 | Process control                                              |
| ----------------- | ---------------------------------- | ------------------------------------------------------------ |
| `CORE::kill`      | every perl; tree kill since 5.10.0 | the emulation above                                          |
| `Win32`           | 5.8.4 (Module::CoreList)           | none: `GetLastError`, `FormatMessage`, `GetCurrentProcessId` |
| `Win32CORE`       | 5.8.9 (Module::CoreList)           | loads the `[CORE]` Win32 functions without `use Win32`       |
| `Win32API::File`  | 5.8.9 (Module::CoreList)           | none: files and handles only                                 |
| `Win32::Process`  | not core                           | `KillProcess`, `Open`, ...                                   |
| `Win32::API`      | not core                           | could call any Win32 function                                |

The conclusion is that, with core modules on 5.8, `CORE::kill` is the
only way to reach `OpenProcess`, `TerminateProcess`, and
`GenerateConsoleCtrlEvent`. No core module wraps them, on any perl
version. `Win32` (5.8.4 and later) adds only error reporting. There's
no fallback to need: `CORE::kill` exists everywhere. Running
`taskkill.exe` would be one, but it's an outside program, and it
doesn't fit "standalone with core modules".

### Proposed behavior

* **`-l`, `-l N`, lookup, and range checks**: the same run-time rules
  as everywhere. USR1, for example, is an unknown signal with exit 2,
  and numbers past 25 are too. Numbers 1 to 25 with no name (3, 5) are
  accepted and passed to `kill`, as FreeBSD accepts unnamed numbers.
* **Sending**: `CORE::kill` with a non-negative number, once per
  process ID. Never pass a negative signal, which would kill a tree.
* **POD**: say plainly that on Windows only 0, INT, TERM, and BREAK
  are anything but termination, and that every other signal ends the
  process with the signal number as its exit code.
* **Process IDs**: the same strtol and 32-bit rules. A negative ID or
  0 goes to `kill` and fails with EINVAL. There are no process groups,
  and kill's own perl has no pseudo-processes to find.
* **Errors**: `kill: ARG: Invalid argument` and exit 1, from `$!` as
  it is.

### Tests

t/kill/windows.t runs only when `$^O eq 'MSWin32'` and skips elsewhere.
It starts children with `system(1, ...)` and checks the following:

* KILL ends a child with exit code 9.
* HUP ends a child with exit code 1.
* `-s 0` leaves it alive.
* A missing process is EINVAL, exit 1.
* `-- -99999999` is EINVAL.
* USR1 is an unknown signal.

All of these are marked UNVERIFIED in comments, since nothing here
runs Windows. t/kill/files.t's cases that need no child also run on
Windows. Its cases with children, missing processes, or process groups
skip there.

## Options to support and leave out

| Item                                     | Decision | Why                                                               |
| ---------------------------------------- | -------- | ----------------------------------------------------------------- |
| `-s SIG`, `-SIG`, `-l [N]`               | support  | the BSD interface                                                 |
| `--`                                     | support  | needed for negative process group IDs                             |
| signal 0                                 | support  | Perl's `kill 0, $pid` works on 5.8                                |
| numbers for `-s` and `-SIG9`             | support  | FreeBSD's `str2sig` takes them                                    |
| `RTMIN+n` and `RTMAX-n`                  | support  | FreeBSD's `str2sig` and `sig2str`, where `%Config` has `RTMIN`    |
| `%job` arguments                         | leave    | only in the shell builtin (`#ifdef SHELL`); a program has no jobs |
| `-n`, `-q`, `-L`, `--timeout`, etc.      | leave    | not BSD options; GNU and util-linux additions                     |
| `%Config` aliases (`IOT`, `CLD`, `POLL`) | leave    | FreeBSD rejects them (`s_alias`)                                  |
| Win32 API calls beyond `CORE::kill`      | leave    | no core module provides them                                      |

Everything planned needs only `Config`, `File::Basename`, and `POSIX`
if anything, all core in 5.8.

## Implementation steps

Each step removes the `.todo` files listed and leaves `prove -l t/kill`
passing. The rest stay TODO until their step.

1. Modulino skeleton: metadata, package, constants, `run`/`new`/`_run`,
   `error`, `usage` on stderr with exit 2, the program name `kill`, and
   usage when there's no process ID. Keep the current parsing for now.
   Removes: `usage_no_args`, `name_no_pid`, `s_no_pid`,
   `pid_nonexistent`, `pids_nonexistent`, `mixed_nonexistent`, and the
   windows.t missing-process TODO.
2. `signal_table` and `signal_list` for plain `-l`. Removes: `list`.
3. `sig2str` and `list_signals` for `-l N`. Removes: the other
   fourteen `list_*` cases.
4. `str2sig`, `parse_signal`, and `unknown_signal`. Removes:
   `s_missing_arg`, `s_unknown`, `s_number`, `s_zero`, `s_alias`,
   `s_rtmin_plus`, `name_unknown`, `name_sig_number`, `n_option`,
   `number_bad`, `number_too_big`, `lone_dash`, and the windows.t `-s 0`
   and USR1 TODOs.
5. Skip one `--` after the signal option. Removes: `double_dash`,
   `double_dash_no_pid`, `double_dash_word`, `name_double_dash`,
   `pid_negative_group`, and the windows.t `--` TODO.
6. `parse_pid` with strtol rules and the `pid_t` range, stopping at the
   first illegal ID. Removes: `pid_empty`, `pid_letters`,
   `pid_trailing_junk`, `pid_trailing_space`, `pid_leading_space`,
   `pid_plus_sign`, `pid_overflow`, `mixed_illegal`, `name_twice`.
7. POD: synopsis, options, exit status, the macOS and Windows notes,
   and the special process IDs. Check that t/910.meta.t and
   t/990.pod.t pass.
8. Optional: in-process tests that call `PerlPowerTools::kill->run`
   with a made-up signal table (Windows' or FreeBSD's) to test those
   rules on any system.

## Open questions

1. **The listed set off BSD.** On Linux the rules list 1 to 31 and
   treat 32 and 33 as unnamed. On Windows they list 14 names with gaps.
   A FreeBSD perl's `%Config` may name 32 and 33 (`THR`, `LIBRT`),
   which FreeBSD's kill doesn't list. Is "listed = real names below the
   realtime range" the rule we want?
2. **Windows names.** `%Config` makes QUIT the name for 21 and BREAK an
   alias, so `-BREAK` would be an unknown signal. Should Windows accept
   BREAK anyway?
   **Decided:** yes, on MSWin32 only. There BREAK is a name for 21,
   which Perl's kill turns into a console Ctrl-Break event. `-l`
   doesn't list it. Everywhere else the FreeBSD rule holds.
3. **Windows errors.** Every failure is EINVAL. `Win32::GetLastError`
   is core since 5.8.4. After a failed `kill`, it may hold
   `OpenProcess`'s error (87 for no such process, 5 for access denied),
   which could become ESRCH or EPERM messages. That's unverified, and
   it's extra Windows code. Is it worth it?
4. **Windows TERM.** The default signal goes through
   `GenerateConsoleCtrlEvent`, so it often fails. Should the POD just
   say so, or should Windows fall back to TerminateProcess?
5. **`pid_t` width.** `%Config` doesn't give it. The plan assumes 32
   bits, which is true on FreeBSD, macOS, Linux, and Windows.
6. **Perl 5.8.x on Windows.** The win32.c read here is blead. Whether
   5.8's `win32_kill` already had the console events is unverified.
   Tree kill is documented from 5.10.0.
7. **MANIFEST.** Should t/kill, t/kill/kill_signals.pl, and t/data/kill
   go into MANIFEST? t/data/bc and t/data/dc aren't listed now.
