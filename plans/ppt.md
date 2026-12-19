# Reimplementation plan for ppt

bin/ppt is rewritten as a modulino in the style of bin/arch, so it
matches the other tools and can be tested in-process. Along the way it
gets the fixes listed below. This plan records the goal, what the old
program did, what was decided, and what is still open. The work is on
the branch `worktree-ppt-modulino`.

## Sources

| Source                       | Revision                                                    |
| ---------------------------- | ----------------------------------------------------------- |
| bin/ppt on master            | `275818d`, which has the multiple-files fix (#1107)         |
| bin/ppt from CPAN, ppt 0.10  | the 2001 original by Mark-Jason Dominus                     |
| `85b811c` (#1082, mknos)     | added `-d`, the space after `\|`, and skipping border lines |
| bin/arch                     | the modulino layout to follow                               |
| bsdgames `ppt`               | `ppt.c` 1.16 from a mirror; read, not run                   |
| NetBSD, OpenBSD `ppt`        | `ppt.c` 1.19 and 1.17; read, not run                        |
| Seventh Edition `ppt`        | manual page only; couldn't find the source                  |

## The old program

### Format

Each input byte becomes one row of tape:

    | oo  o.  o|

The byte goes through `unpack 'B8'`, then `s/.(....)(...)/$1.$2/`
drops the high bit and puts the feed-hole dot after the fifth hole,
then `tr/01/ o/` punches the holes. A line of `----------` comes
before the first row. These three statements and the border are all
that survive of the original in the rewrite, and `-b` changed the
substitution.

### History

* The 2001 original printed `----------` at both ends. #1082 put
  `exit 0` before the closing `print`, so the bottom border became dead
  code. #1082 also added the space after the first `|` to match
  bsdgames.
* From 2001 until #1107, only the first file was encoded. The original
  ran under `perl -0777`, and `split //, <>` reads `<>` in scalar
  context, which in slurp mode returns only the first file.
* ppt has never handled UTF-8 or 8-bit data. The Pod has always said
  only the low seven bits are punched. `é` (`C3 A9`) comes back as
  `C)`.
* The CPAN versions never stated a license, so the metadata `License:`
  was blank, and ppt was on xt/pod-structure.t's TODO list.

## Modulino structure

Follow bin/arch:

* `package PerlPowerTools::ppt;` with `our $VERSION = '2.0';` and
  `__PACKAGE__->run(@ARGV) unless caller;`
* `EX_SUCCESS` (0) and `EX_FAILURE` (1), and a `BORDER` constant for
  the `----------` line.
* `error`, `output`, `error_fh`, `output_fh`, `input_fh`, `usage`,
  `usage_message`, `version_message`, and `exit`, so a test subclass
  can capture everything.
* Option parsing by hand, like arch's: `-b`, `-d`, `--help`,
  `--version`, and `--`. A bad option prints
  `ppt: illegal option -- x` and the usage.

### Subroutines

| Subroutine    | Job                                                          |
| ------------- | ------------------------------------------------------------ |
| `run`         | read the options, set binary output, encode or decode        |
| `inputs`      | the file arguments, or `-` if there are none                 |
| `open_input`  | `-` is standard input; files open `:raw`; report a failure   |
| `input_name`  | `-` prints as `standard input` in messages                   |
| `encode`      | borders, rows, the non-ASCII warning, and the exit status    |
| `encode_byte` | one byte to one row, without the high bit unless it's `-b`   |
| `decode`      | rows back to bytes; stop at an invalid line                  |
| `decode_line` | one line to a byte, an empty string for a border, or undef   |

## Fixes

| Fix                     | Decision | Behavior                                                                 |
| ----------------------- | -------- | ------------------------------------------------------------------------ |
| bottom border           | done     | `----------` after the last row again, as in 2001                        |
| a missing file          | done     | report it, go on with the rest, and exit 1; for encode and decode        |
| binary mode             | done     | files open `:raw`; standard input and output are `binmode`               |
| strict decoding         | done     | see below                                                                |
| non-ASCII warning       | done     | see below                                                                |
| license                 | done     | `artistic2`                                                              |
| author                  | done     | brian d foy, noting that Mark-Jason Dominus wrote the original           |
| merge the two tests     | done     | t/ppt/ppt.t folded into t/ppt/modulino.t                                 |
| keep the 8th bit        | done     | only with `-b`; see below                                                |
| `-q` for the warning    | leave    | only if someone asks                                                     |

### Strict decoding

A row must be `|`, five hole positions, `.`, three hole positions, and
`|`, and a hole position is a space or an `o`. Spaces or tabs may come
before the first `|`, and a trailing CR is stripped so CRLF tape
decodes. A line of only `-` or `_` is a border and decodes to nothing.
An `o` in the first position decodes as the high bit, which `-b` and
the BSD versions punch.

Now rejected: a tab inside a row, rows too short or too long, a missing
or misplaced `.`, anything after the last `|`, and an empty line. An
invalid line prints `invalid input: <<LINE>>` and exits 1 (it was 255).

### Eighth bit

`-b` punches all eight bits of each byte and turns off the non-ASCII
warning, so any input survives a round trip. Without it, the tape is
the same 7-bit format as before. mknos suggested handling 8-bit data
on #1108.

`-d` always reads the eighth track, so it accepts `-b` and ignores it.
OpenBSD's `-b` is different: its encoder always punches all eight
bits, and `-b` only goes with `-d`, to write raw bytes instead of
escapes.

### Non-ASCII warning

Without `-b`, the first time encoding meets a byte at 0x80 or above,
ppt warns once on standard error, naming the file or `standard input`:

    ppt: warning: FILE has non-ASCII bytes; only the low 7 bits are punched

Standard output doesn't change and the exit status stays 0, since the
tape is still valid. Decoding has nothing to warn about.

## Differences from the old program

Without `-b`, encoded and decoded output is byte for byte the same as
master's `275818d`, except for the bottom border. That was checked on
bin/bc, two files, all 256 byte values, empty input, and decode round
trips. The other differences are:

| Situation        | Old                           | New                              |
| ---------------- | ----------------------------- | -------------------------------- |
| a missing file   | Perl's message, `at ... line` | `ppt: can't open FILE: ...`      |
| missing status   | exit 0                        | exit 1                           |
| invalid tape     | exit 255                      | exit 1                           |
| a bad option     | Getopt's `Unknown option: x`  | `ppt: illegal option -- x`       |
| `-b`             | none                          | punches all eight bits           |
| `--help`         | none                          | usage on standard output, exit 0 |
| `--version`      | none                          | version message, exit 0          |

## Tests

t/ppt/modulino.t drives a `Local::ppt` subclass in-process, overriding
the filehandles and `exit`, and runs bin/ppt out of process once for
the command line. It calls `skip_without_test_data()`, because several
cases read t/data/ppt, which isn't in the distribution.

| Area           | Cases                                                               |
| -------------- | ------------------------------------------------------------------- |
| `encode_byte`  | `A`, NUL, DEL, and `\xc1` with and without its high bit             |
| `decode_line`  | 16 rows: valid, high bit, borders, leading space or tab, CR, bad    |
| encoding       | standard input, empty input, files, `-`, borders, non-ASCII warning |
| `-b`           | all 256 bytes round trip, no warning, same tape for ASCII           |
| decoding       | round trip, CRLF tape, stops at an invalid line                     |
| errors         | a missing file in both modes, a bad option                          |
| options        | `--help`, `--version`, `--`                                         |
| binary mode    | CRLF bytes come through `open_input` unchanged                      |

## Answered questions

* **bsdgames.** Its source has the same 5-dot-3 rows and always punches
  the high bit. Its border is a line of underscores, which `-d` skips.
  NetBSD and OpenBSD do the same.
* **Windows.** The tests pass at `716c0c8` on Perl 5.40 and in GitHub's
  Windows CI. The first version looked for a `crlf` layer and failed
  there, because Windows still lists that layer after `:raw`. Now the
  test compares CRLF bytes instead.

## Open questions

1. **The CLAUDE.md commit.** The commit that lets Claude commit when
   told to is on this branch. Keep it in the merge or move it to
   master separately.
