# Reimplementation plan for xargs

The current `bin/xargs` (Gurusamy Sarathy) has an empty License in its
metadata, so it gets a new implementation with `Author: brian d foy` and
`License: artistic2`, written like `bin/bc`. This plan is the groundwork.
The tests are already in place:

* `t/xargs/xargs.t`: the original table tests. They all pass, and
  FreeBSD agrees with all of them.
* `t/xargs/files.t`: data-driven cases in `t/data/xargs/`, one per
  `NAME.args`, with `NAME.stdin`, `NAME.stdout.txt`, `NAME.stderr.txt`,
  `NAME.exit`, an optional `NAME.skip` (`OSNAME reason`), and
  `NAME.todo` for cases the current tool gets wrong.

Utilities are `$^X -e` one-liners. An `.args` line that is exactly
`PERL` becomes `$^X`, and the path to perl in the output is turned back
into `PERL`.

## Reference and sources

FreeBSD's xargs is the reference:

* `usr.bin/xargs/xargs.c`, `strnsubst.c`, `pathnames.h`, and `xargs.1`
  (`.Dd September 21, 2020`) in freebsd-src main. The last commit to
  `xargs.c` is a7fa987abe1f ("xargs: Limit -n to {ARG_MAX}",
  2025-07-26). The newest commit under `usr.bin/xargs` is b26f93a46503
  ("xargs: Convert tests to ATF", same day).
* `lib/libc/stdlib/getopt_long.c` (built with `GNU_COMPATIBLE`),
  `lib/libc/stdlib/strtonum.c`, and `lib/libc/gen/err.c`, for the
  message text.

FreeBSD xargs can't run here, so the expected output comes from two
places:

* **Captured** from macOS 15.7.9 `/usr/bin/xargs` (Apple's copy of
  FreeBSD xargs) wherever the FreeBSD source does the same thing. This
  covers most cases.
* **Derived** by tracing `xargs.c` by hand: `eof_string_first`,
  `L_and_n`, `n_and_L`, `L_blank_lines`, `L_trailing_blank`,
  `replace_blank_lines`, `L_1_blank_line`, and `x_double_space`. All
  except `eof_string_first` match macOS with `COMMAND_MODE=legacy`.

## FreeBSD behavior summary

### Synopsis

    usage: xargs [-0opt] [-E eofstr] [-I replstr [-R replacements] [-S replsize]]
                 [-J replstr] [-L number] [-n number [-x]] [-P maxprocs]
                 [-s size] [utility [argument ...]]

* The option string is `+0E:I:J:L:n:oP:pR:S:s:rtx`, and `getopt_long`
  adds the long names in the table below.
* The leading `+` stops options at the first non-option, so
  `xargs util -n 1` passes `-n 1` to `util` (`options_end_at_utility`).
* `--` also ends options (`double_dash`).
* The default utility is `_PATH_ECHO`, `/bin/echo` (`default_echo`,
  `default_echo_trace`).

### Options

| Option                   | Meaning                                                                           | Cases                                         |
| ------------------------ | --------------------------------------------------------------------------------- | --------------------------------------------- |
| -0, --null               | NUL ends an argument and a line; quotes, backslash, blanks are literal            | null*, long_null                              |
| -E eofstr                | a token equal to eofstr is a logical end of input                                 | eof_string*                                   |
| -I replstr               | sets -L 1; replace replstr in the arguments with the line                         | replace*                                      |
| -J replstr               | put the input arguments where the first whole-argument replstr is                 | J*                                            |
| -L number                | run after this many newlines                                                      | L_*                                           |
| -n number, --max-args    | arguments per command (default 5000, at most ARG_MAX)                             | n_*, default_max_args, long_max_args*         |
| -o                       | child stdin is /dev/tty instead of /dev/null                                      | none (needs a tty)                            |
| -P maxprocs, --max-procs | run up to maxprocs commands at once; 0 or too many means RLIMIT_NPROC             | P_*                                           |
| -p, --interactive        | show the command, then `?...`, and run it if the answer matches the yes pattern   | none (needs a tty)                            |
| -R replacements          | with -I, replace in at most this many arguments (default 5, negative is no limit) | replace_R*                                    |
| -r, --no-run-if-empty    | accepted and ignored; empty input never runs anything                             | r_*                                           |
| -S replsize              | with -I, the most bytes an argument may grow to (default 255)                     | replace_S*                                    |
| -s size, --max-chars     | the most bytes for the command line                                               | s_*, x_too_long, not_x_too_long, arg_too_long |
| -t, --verbose            | print each command to stderr before running it                                    | trace*, long_verbose                          |
| -x, --exit               | stop if the arguments don't fit; needs -n                                         | x_*                                           |

The options are processed in order:

* -I sets `Lflag = 1` and clears -J.
* -J clears -I.
* -L and -n are independent; both limits apply.
* -s replaces the default size outright, so the environment isn't
  subtracted.

Checks after option parsing, in FreeBSD's order:

1. -R without -I, or -S without -I: usage (`replace_R_without_I`,
   `replace_S_without_I`).
2. With -I, -R defaults to 5 and -S to 255.
3. -x without -n: usage (`x_without_n`).
4. -I or -L turns on -x.
5. An empty replstr: `xargs: replstr may not be empty` (`replace_empty`).

`strtonum` checks the numbers. Its errors are `xargs: -n 0: too small`,
`xargs: -n abc: invalid`, and `-n 2x` is invalid too. See `n_zero`,
`n_negative`, `n_invalid`, `n_trailing_garbage`, `L_zero`, `s_invalid`,
and `P_invalid`. `-R 0` gives `xargs: -R 0: must be non-zero`
(`replace_R_zero`).

A bad option prints a getopt message, then the usage, and exits 1. The
messages come from `getopt_long` with `GNU_COMPATIBLE`:

* `xargs: invalid option -- Z` (`usage_invalid_option`). It is
  `illegal option` if `POSIXLY_CORRECT` is set, so the test deletes it.
* `xargs: option requires an argument -- n` (`n_missing`).
* `` xargs: unrecognized option `--bogus' `` (`long_unknown`).

### Input parsing and when a command runs

* Blanks (space, tab) and newlines end an argument. An empty argument
  is only made when it was quoted (`whitespace`, `blank_input`,
  `quote_empty`). The last line needs no newline
  (`no_trailing_newline`).
* `'...'` and `"..."` group text. Each kind is literal inside the
  other, and a backslash is literal inside both (`quote_*`). Quotes can
  sit mid-word (`quote_in_word`).
* A backslash outside quotes escapes the next character, even a
  newline, which stays in the argument (`backslash_*`). A backslash at
  the end is `xargs: backslash at EOF`.
* A newline or the end of input inside quotes is `xargs: unterminated
  quote`, exit 1, and the pending arguments don't run
  (`quote_unterminated_*`, `quote_newline`).
* Every newline counts toward -L, blank lines too. With -0, each NUL
  counts.
* -E matches a whole token after quote removal (`eof_string_quoted`,
  `eof_string_partial`).

At every argument end, whether or not it made an argument, FreeBSD
runs the command if any of these hold:

    xp == endxp || p > ebp || ch == EOF || (Lflag <= count && xflag) || foundeof

`Lflag` defaults to 0, and the line count resets after each run. That
has these effects:

* -n and -L both apply: whichever limit is hit first runs the command
  (`L_and_n`, `n_and_L`).
* -x without -L runs after every argument end. So `-x -n 2` runs one
  argument at a time (`x_fits`, `x_fits_n_3`). A second blank in a row
  runs the utility with no input arguments (`x_double_space`).
* A blank line can reach the -L count with nothing pending, and then
  the utility runs with no input arguments (`L_1_blank_line`,
  `L_blank_lines`). A line ending in a blank is not continued
  (`L_trailing_blank`).
* With -I, each blank line runs the utility once, with the replstr
  replaced by nothing (strnsubst turns a NULL line into "")
  (`replace_blank_lines`).
* At the -E token, the pending arguments run. If there are none, the
  utility still runs once with only its own arguments
  (`eof_string_first`). Nothing after the token is read.
* At EOF with nothing since the last run, nothing runs, so empty input
  runs nothing (`empty_input`, `r_empty`).

### -I, -J, -R, -S

* -I builds the line from its tokens joined by single spaces. So
  leading and trailing blanks go away and quotes are processed
  (`replace`, `replace_quotes`).
* Every occurrence within an argument is replaced, in at most -R
  arguments (`replace_default_count`, `replace_R`,
  `replace_R_negative`). The utility name is never replaced
  (`replace_not_utility`).
* An argument that would grow past -S bytes, counting its NUL, gives
  `xargs: command line cannot be assembled, too long` and exit 1
  (`replace_S_too_long`).
* strnsubst quirk: if an argument's length equals -S exactly, it is
  left alone with no error.
* -J replaces only an argument that is exactly replstr, and only the
  first one. If none matches, the input arguments go at the end (`J`,
  `J_twice`, `J_not_whole_arg`).

### Size limits

* The default size is `sysconf(_SC_ARG_MAX) - 4096`, less
  `strlen + 1 + sizeof(char *)` for each environment entry. -s sets it
  outright.
* The utility and its arguments, each plus 1, come off the size. If
  that leaves 0 or less, the error is `xargs: insufficient space for
  command` (`s_too_small`). The default utility counts as
  `strlen("/bin/echo")`, with no +1.
* Input arguments fill a buffer of what's left, each plus its NUL
  (`s_split`, `s_exact`, `not_x_too_long`).
* A single argument that can't fit is `xargs: insufficient space for
  argument` (`arg_too_long`). With -x, a full buffer before -n is
  reached is `xargs: insufficient space for arguments` (`x_too_long`).
* The default -n is 5000 (`default_max_args`).

### Running the utility

* The child's stdin is /dev/null (`child_stdin_is_null`), or /dev/tty
  with -o.
* -t prints argv to stderr, separated by single spaces and unquoted,
  then a newline (`trace`, `trace_quotes`).
* -p prints the same text, then `?...`, and reads a line from /dev/tty.
  If /dev/tty can't be opened, it falls back to -t.

### Exit status

| Status | When                                                                         | Cases                 |
| ------ | ---------------------------------------------------------------------------- | --------------------- |
| 0      | every command exited 0, or nothing ran                                       | most                  |
| 1      | a usage or input error, or a command exited 1 to 254 (xargs keeps going)     | status_child_nonzero  |
| 1      | a command exited 255: `xargs: UTIL: exited with status 255; aborting`        | status_child_255      |
| 1      | a signal killed a command: `xargs: UTIL: terminated with signal N; aborting` | status_child_signal   |
| 126    | exec failed for a reason other than ENOENT: `xargs: UTIL: Permission denied` | status_not_executable |
| 127    | exec failed with ENOENT: `xargs: UTIL: No such file or directory`            | status_not_found      |

* FreeBSD never exits 123, 124, or 125. Those are GNU xargs's statuses;
  POSIX only says "1-125".
* After a 255 exit, a signal, or an exec failure, xargs stops reading,
  waits for the other children, and exits.

## macOS differs

These macOS behaviors no longer set expectations:

* **unix2003 mode (the macOS default):**
  * -L clears -n and -n clears -L, so the last one wins.
  * Blank lines don't count for -L.
  * A line ending in a blank continues onto the next.
  * Consecutive blank lines with -I run only once.
  * `COMMAND_MODE=legacy` turns all of this off and matches FreeBSD.
* **-E with nothing pending:** macOS exits without running the utility.
  FreeBSD runs it once.
* **Bounds:** macOS's -n upper bound is INT_MAX instead of ARG_MAX, and
  its default size subtracts MAXPATHLEN instead of 4096.
* **Process creation:** macOS uses `posix_spawnp`, and FreeBSD uses
  `vfork` and `execvp`. The messages and statuses are the same.

The two agree on the messages, statuses, long options, and the `-x`
behavior.

## Gap list

Each gap has TODO cases in `t/data/xargs/`, and each `.todo` file gives
the reason. `L_trailing_blank` passes against the current tool, because
FreeBSD doesn't continue lines either.

| Gap in the current bin/xargs                                                                          | TODO cases                                                                              |
| ----------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------- |
| no -E, -J, -P, -R, -S, -r, -x                                                                         | eof_string*, J*, P_*, replace_R*, replace_S*, r_*, x_*                                  |
| no long options                                                                                       | long_*                                                                                  |
| Getopt::Std usage text and exit 255                                                                   | usage_invalid_option, n_missing                                                         |
| number errors aren't `too small` / `invalid`                                                          | n_zero, n_negative, n_invalid, n_trailing_garbage, L_zero, s_invalid                    |
| quote characters stay in the arguments (quotewords keep=1)                                            | quote_*, trace_quotes, replace_quotes                                                   |
| backslash doesn't escape; backslash-newline loses text                                                | backslash_*                                                                             |
| no unterminated-quote or backslash-at-EOF errors                                                      | quote_unterminated_*, quote_newline, backslash_at_eof                                   |
| -0 still splits on newlines                                                                           | null                                                                                    |
| blank lines are skipped instead of counting toward -L                                                 | L_blank_lines, L_1_blank_line                                                           |
| leftover -n arguments carry into the next -L batch                                                    | L_and_n, n_and_L                                                                        |
| -I doesn't trim, replaces everywhere and in the utility name, skips blank lines, accepts ''           | replace, replace_default_count, replace_not_utility, replace_blank_lines, replace_empty |
| no default limit of 5000 arguments                                                                    | default_max_args                                                                        |
| -s counts only argument text, and has no size errors                                                  | s_split, s_exact, s_too_small, not_x_too_long, arg_too_long                             |
| -t prints `exec 'a', 'b'`; default utility isn't /bin/echo                                            | trace*, replace_trace, default_echo_trace                                               |
| exits 0 after a failed command; 1 instead of 126/127; ignores signals; 255 message lacks "; aborting" | status_*                                                                                |

## Proposed structure

A modulino like `bin/bc`:

    package PerlPowerTools::xargs;
    use constant EX_SUCCESS  => 0;
    use constant EX_FAILURE  => 1;   # input errors, failed commands, 255, signals
    use constant EX_USAGE    => 1;
    use constant EX_NOEXEC   => 126;
    use constant EX_NOTFOUND => 127;
    exit( __PACKAGE__->run(@ARGV) ) unless caller();

| Subroutine                    | Job                                                                                         |
| ----------------------------- | ------------------------------------------------------------------------------------------- |
| run                           | class method; optional leading hashref of options for new; returns a status                 |
| new                           | constructor with FreeBSD's defaults (nargs 5000, Lflag 0, maxprocs 1)                       |
| _run                          | process_arguments, validate_options, set up the buffer, then the input loop                 |
| process_arguments             | a small getopt_long work-alike: bundling, `-nN` and `-n N`, `+` semantics, `--`, long names |
| parse_number                  | strtonum's checks and `too small` / `too large` / `invalid` messages                        |
| validate_options              | the post-parse checks in FreeBSD's order                                                    |
| parse_input                   | one character at a time, the same state machine and run condition as FreeBSD                |
| prerun                        | -I substitution with the -R count, then run                                                 |
| strnsubst                     | FreeBSD's strnsubst rules, quirks included                                                  |
| run_command                   | -t/-p output, start the child with stdin from the null device                               |
| wait_children                 | -P bookkeeping; the 126/127, 255, and signal handling                                       |
| prompt                        | -p: read a line from the terminal and match the yes pattern                                 |
| default_size                  | ARG_MAX less 4096 and the environment                                                       |
| usage, error                  | messages to error_fh and the status                                                         |
| input_fh, output_fh, error_fh | I/O hooks for tests, as in bc                                                               |

Mirroring parse_input's state machine and its run condition closely is
the easiest way to get the edge cases right. Most of them come from
`(Lflag <= count && xflag)` and from `count` counting every newline.

## Options to support

Support every FreeBSD option, including the long names. They all work
in core Perl 5.8:

* -P needs `fork` and `waitpid`. Windows emulates fork, and
  `system(1, ...)` is the usual alternative there. -P 1 always works.
* -p and -o need the terminal: `/dev/tty` on Unix, `CON` on Windows.
  `File::Spec->devnull` gives stdin's null device.
* The default size needs ARG_MAX:
  `POSIX::sysconf(POSIX::_SC_ARG_MAX())` where it's defined, and
  otherwise a fixed fallback (32767 on Windows). The -n upper bound
  uses the same value.
* For 126 vs 127, Perl needs the exec error. `system` returns -1 with
  `$!` set when it can't start the program. A fork-and-exec version can
  pass errno back through a pipe, since Perl has no vfork memory
  sharing.

Nothing has to be left out. The data-driven tests can't check -p, -o,
or -P with more than one process.

## Implementation steps

Each step should turn some TODO cases into passes. Delete a `.todo`
file when its case passes.

1. Skeleton: metadata, package, constants, run, new, POD, and the same
   no-option behavior as now. `t/xargs/xargs.t` keeps passing.
2. process_arguments, usage, and the post-parse checks: usage_*,
   n_missing, long_unknown, x_without_n, replace_*_without_I,
   replace_empty.
3. parse_number: n_*, L_zero, s_invalid, P_invalid, replace_R_zero.
4. parse_input with quotes and backslash: quote_*, backslash_*.
5. run_command, wait_children, and the statuses: status_*,
   child_stdin_is_null, default_echo.
6. -t output: trace*, default_echo_trace, long_verbose.
7. The run condition with -n, -L, and -x, plus newline counting:
   default_max_args, L_*, n_and_L, x_fits*, x_double_space,
   long_max_args*.
8. Size accounting: s_*, x_too_long, arg_too_long, not_x_too_long.
9. -0: null*, long_null.
10. -E: eof_string*.
11. -I with -R and -S (prerun, strnsubst): replace*.
12. -J: J*.
13. -r and -P: r_*, P_*.
14. -p and -o, checked by hand from a terminal.

## Open questions for the maintainer

1. **Exit statuses.** The task asked for 123, 124, and 125, but FreeBSD
   exits 1 for a failed command, a 255 exit, and a signal. Only 126 and
   127 are distinct. The tests follow FreeBSD.
2. **Derived cases.** Eight expected outputs were derived from the
   source, not run on FreeBSD. Running those cases on a FreeBSD system
   would settle them.
3. **Odd FreeBSD behavior.** With -x, or with blank lines under -L, the
   utility runs with no input arguments. Should the Perl version copy
   that exactly (as the tests require) or treat it as a bug?
4. **The default utility.** FreeBSD runs `/bin/echo`, and -t shows that
   path, but Windows has no echo program. Should the Perl version run
   its own echo when there's no utility, and still print `/bin/echo`
   for -t?
5. **Option parsing.** Perl 5.8's Getopt::Long has no
   `GetOptionsFromArray`, and neither Getopt module prints FreeBSD's
   messages without a warn handler. Is a small hand-written getopt OK?
6. **Windows arguments.** `system LIST` goes through a command line, so
   arguments with blanks or quotes, or empty ones, may not arrive
   intact. Should run_command quote for Win32, or should those cases
   get `.skip` files once someone runs them there?
