# Plan: reimplement bin/strings

The old `bin/strings` (Nathan Scott Thompson, 1999) had an empty
`License:` field, so a new implementation in the style of `bin/bc`
replaced it: Author brian d foy, License artistic2. This plan and the
tests in `t/strings/` and `t/data/strings/` were the groundwork, and
all of the implementation steps below are done.

The reference is FreeBSD's strings, which is elftoolchain's.

## Sources

* `contrib/elftoolchain/strings/strings.c` and `strings.1` from
  https://github.com/freebsd/freebsd-src, main branch. The last commit
  to touch strings.c is `5eac9c1cb009615c1d9371e1ea757503a1c010e6`
  ("strings: extends rights", 2019-07-16). The file still carries the
  older tag `$Id: strings.c 3648 2018-11-22 23:26:43Z emaste $`, and the
  man page has `$Id: strings.1 3360 2016-01-24 18:34:06Z jkoshy $`.
* `lib/libc/stdlib/getopt_long.c` from the same repository, for the
  option-parsing messages and argument permutation.
* `contrib/elftoolchain/libelftc/make-toolchain-version`
  (`$Id: make-toolchain-version 3731 2019-04-06 14:28:34Z jkoshy $`),
  which generates the version string.
* For the "macOS differs" section: macOS `/usr/bin/strings`
  (cctools-1030.6.3, Xcode 26.3) and cctools `misc/strings.c` from
  https://github.com/apple-oss-distributions/cctools.

I read the FreeBSD sources through a web-fetch agent. I could not run
FreeBSD's strings, so **none of the expected output was captured from a
binary**. I wrote a small Perl model of strings.c and getopt_long.c
(outside the repository) and generated the expected files for the
non-ELF fixtures from it. The ELF fixtures and their expected output
came later, in step 8, from a separate script, also outside the
repository. Which files are ELF and which sections to scan come from
elftoolchain's libelf (`elf_begin`, `gelf_getehdr`, `elf_nextscn`).

## BSD behavior summary

### Synopsis

    strings [-a] [-e encoding] [-f] [-h] [-n number | --bytes=number | -number] [-o] [-t radix] [-v] [file ...]

### Options

| Option       | Long form           | Meaning                                                            |
| ------------ | ------------------- | ------------------------------------------------------------------ |
| `-a`         | `--all`             | Scan the whole file, not just an ELF file's loadable sections.     |
| `-e ENC`     | `--encoding=ENC`    | Character encoding. Only the first character of ENC counts.        |
| `-f`         | `--print-file-name` | Print `NAME: ` before each string.                                 |
| `-h`         | `--help`            | Print the usage text on stderr and exit 1.                         |
| `-n N`       | `--bytes=N`         | Minimum length, from `strtoimax`. Trailing characters are ignored. |
| `-0` to `-9` | none                | `min_len = min_len * 10 + digit`. `-12` and `-1 -2` both mean 12.  |
| `-o`         | none                | Same as `-t o`.                                                    |
| `-t R`       | `--radix=R`         | Offsets in `d`, `o`, or `x`. Only the first character of R counts. |
| `-v`, `-V`   | `--version`         | Print `strings (VERSION)` on stdout and exit 0.                    |

| Encoding | Meaning                                  |
| -------- | ---------------------------------------- |
| `s`      | 7-bit, the default                       |
| `S`      | 8-bit: bytes over 127 count as printable |
| `b`, `l` | 16-bit big-endian or little-endian units |
| `B`, `L` | 32-bit big-endian or little-endian units |

### Argument parsing

* The optstring is `1234567890ae:fhn:ot:Vv`, through FreeBSD's
  `getopt_long`. Options can be bundled (`-o8`, `-n5`), and an option's
  value can be attached or the next argument, even one that starts
  with `-` (`-n -1`).
* `getopt_long` permutes, so options can come after file names
  (`options_after_file`), unless `POSIXLY_CORRECT` is set. `--` ends
  the options. A lone `-` is a file name, not stdin (`dash_is_a_file`).
* Long options take `=value` or the next argument, and any unambiguous
  prefix works (`--print` in `f_long_abbreviated`).
* `-n` replaces the length so far, and later digits append to it, so
  `-n 1 -2` means 12 (`number_after_n`). A length of 0 after parsing,
  as from `-0`, becomes the default of 4 (`number_zero`).
* `-o` and `-t` set the same radix, so the last one wins
  (`o_then_t_x`, `t_x_then_o`).
* `-e s` and `-e S` don't reset the unit size, so `-e b -e s` reads
  2 bytes per character but looks only at the first. No case covers
  this.

### Scanning

* Printable means tab or `isprint` in the C locale (0x20 to 0x7E). The
  program never calls `setlocale`. With `-e S`, bytes over 127 are
  printable too. Newline, CR, form feed, vertical tab, and DEL end a
  string (`chars_file`, `chars_stdin`).
* For a wide encoding, a unit is printable only if its value is tab or
  0x20 to 0x7E, so only ASCII text in UTF-16 or UTF-32 is found. Units
  are read from the start of the scan, so a wide string at an odd
  offset is never found. The output is one byte per unit.
* The scanner reads `min_len` units. If one isn't printable, it drops
  the candidate and starts again after that unit. Otherwise it prints
  the candidate and every printable unit after it, then a newline. The
  unit that ends a string is used up and not printed.
* A string of at least `min_len` characters at the end of the input is
  printed even with no terminator (`eof_file_at_min`).
* The offset is where the string starts, in bytes from the start of
  each file (`multiple_files_t_d`).
* Output is `NAME: ` (with `-f`), then the offset as `%7ju `, `%7jo `,
  or `%7jx ` (right-aligned in 7 columns with spaces, lowercase hex),
  then the string.
* For an ELF file without `-a`, it scans only sections that are not
  `SHT_NOBITS` and have `SHF_ALLOC`, one at a time. Everything else
  (not ELF, or an ELF core file with no sections) is scanned whole. No
  fixture is an ELF file.

### Standard input

With no file operands it reads stdin as `{standard input}`, without
the ELF check (`f_stdin`).

### Errors and exit status

| Situation                    | Message on stderr                                                  | Exit |
| ---------------------------- | ------------------------------------------------------------------ | ---- |
| file can't be opened         | `strings: 'NAME': No such file or directory` (or other `strerror`) | 1    |
| unknown short option         | `strings: invalid option -- z` + usage text                        | 1    |
| short option missing a value | `strings: option requires an argument -- n` + usage text           | 1    |
| unknown long option          | ``strings: unrecognized option `--name'`` + usage text             | 1    |
| long option missing a value  | ``strings: option `--bytes' requires an argument`` + usage text    | 1    |
| value for a no-value option  | ``strings: option `--all' doesn't allow an argument`` + usage text | 1    |
| bad `-e` or `-t` value       | usage text only                                                    | 1    |
| `-h`, `--help`               | usage text only                                                    | 1    |
| `-n` value 0, negative, junk | `strings: option -n should specify a positive decimal integer.`    | 64   |
| ELF file it can't parse      | `strings: NAME: ELF file could not be processed`                   | 1    |

* After a file it can't open, it goes on to the next file and exits 1
  at the end (`error_nonexistent_continue`, `t/strings/unreadable.t`).
* The usage text starts `Usage: strings [options] [file...]` and lists
  each option with its long form. See `t/data/strings/help.stderr.txt`.

### What the source didn't settle

| Question                    | What the tests assume                                                                          |
| --------------------------- | ---------------------------------------------------------------------------------------------- |
| The `-v` version string     | It depends on how FreeBSD builds libelftc. The `version_*` cases match our own format.         |
| A directory operand         | It opens, isn't ELF, and `getc` fails, so no output and exit 0 (`directory`). Not confirmed.   |
| Usage text whitespace       | It came through a web-fetch agent that converts pages. The column alignment is consistent.     |
| Errors from Casper fileargs | That `fileargs_fopen` sets `errno` like `fopen` does, so the `strerror` text is the usual one. |

## macOS differs

macOS strings is Apple's cctools, a different program. Its synopsis is
`strings [-] [-a] [-o] [-t format] [-number] [-n number] [-arch ...] [--] [file ...]`.

| Behavior         | cctools (macOS)                            | elftoolchain (FreeBSD) |
| ---------------- | ------------------------------------------ | ---------------------- |
| `-o`             | decimal, `%7llu `                          | octal, `%7jo `         |
| `-t` padding     | none                                       | 7 columns, spaces      |
| `-f`, `-e`, `-v` | unknown flags                              | supported              |
| long options     | none                                       | yes                    |
| tab              | not printable                              | printable              |
| form feed        | printable in files, not on stdin           | not printable          |
| `-`              | an option: scan all bytes                  | a file name            |
| messages         | `error: PATH: can't open file: NAME (...)` | `strings: 'NAME': ...` |
| `-n 0`           | accepted, prints empty lines               | error, exit 64         |
| object files     | Mach-O sections, `-arch`                   | ELF sections           |

cctools also has bugs that elftoolchain doesn't: a string of exactly
the minimum length at the end of a file is dropped, and stdin cuts
strings off at 1022 characters.

## Gap list

These were the differences between the old `bin/strings` and FreeBSD's
when the tests were written. Each row lists the cases that had a
`.todo` file. Steps 1 to 7 closed every gap, so no `.todo` files are
left. These 21 cases passed with the old tool too: `chars_file`, `chars_file_n_1`, `chars_stdin`,
`default_file`, `default_stdin`, `directory`, `directory_then_file`,
`e_default_wide`, `empty_file`, `empty_stdin`, `eof_file_at_min`,
`eof_file_over_min`, `eof_stdin_at_min`, `multiple_files`, `n_1`,
`n_3`, `n_5`, `n_attached`, `n_stdin`, `option_a`, and
`option_double_dash`.

| Gap                                                       | TODO cases                                                                                                                     |
| --------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| No `-e`                                                   | `e_7bit`, `e_8bit`, `e_8bit_t_d`, `e_16le`, `e_16le_t_d`, `e_16le_stdin`, `e_16be`, `e_32le`, `e_32be_t_d`, `e_word`, `e_long` |
| No long options                                           | `option_a_long`, `n_long_equals`, `n_long_separate`, `t_long`, `f_long`, `f_long_abbreviated`                                  |
| No long options (help and errors)                         | `help_long`, `version_long`, `error_n_long_missing`, `error_unknown_long`, `error_long_extra_argument`                         |
| No `-v`, `-V`, or `-h`                                    | `version_v`, `version_capital_v`, `help`                                                                                       |
| No `-number` form                                         | `number_6`, `number_12`, `number_separate`, `number_zero`, `number_after_n`, `number_after_o`                                  |
| Offsets padded with zeros, not spaces                     | `t_d`, `t_o`, `t_x`, `t_d_stdin`, `o`, `o_stdin`, `t_x_then_o`, `long_file`, `long_stdin`, `multiple_files_t_d`, `f_t_x`       |
| `-o` always beats `-t`                                    | `o_then_t_x`                                                                                                                   |
| `-t` value must be exactly one character                  | `t_word`                                                                                                                       |
| `-f` prints `NAME:` with no space, and stdin is `<stdin>` | `f_file`, `f_multiple`, `f_stdin`, `f_t_x`                                                                                     |
| `-n` with trailing characters is an error                 | `n_trailing`                                                                                                                   |
| Bad `-n` message differs and exits 1, not 64              | `error_n_invalid`, `error_n_negative`, `error_n_zero`                                                                          |
| Getopt::Std messages and its own usage text               | `error_n_missing`, `error_t_missing`, `error_t_invalid`, `error_unknown_flag`, `error_e_invalid`, `error_e_missing`            |
| Options must come before file names                       | `options_after_file`                                                                                                           |
| Stops at the first file it can't open; message differs    | `error_nonexistent`, `error_nonexistent_continue`, `dash_is_a_file`, `t/strings/unreadable.t`                                  |

The old tool also never called `binmode STDIN`, so on Windows it
would translate CRLF and stop at Ctrl-Z on binary stdin. The new one
calls `binmode` on every handle. No case covers that.

## Proposed structure

Follow `bin/bc`:

    =begin metadata
    Name: strings
    Description: extract strings
    Author: brian d foy
    License: artistic2
    =end metadata

    package PerlPowerTools::strings;
    use constant EX_SUCCESS => 0;
    use constant EX_FAILURE => 1;   # a file failed, or usage text
    use constant EX_USAGE   => 64;  # only for a bad -n value

    exit( __PACKAGE__->run(@ARGV) ) unless caller();

| Subroutine                                             | Job                                                                                 |
| ------------------------------------------------------ | ----------------------------------------------------------------------------------- |
| `run( [\%opts], @args )`                               | Make the object, call `_run` in `eval`, turn errors into a status.                  |
| `new( %args )`                                         | Defaults: `min_length => 0`, encoding `s`, unit size 1, no radix.                   |
| `_run( @args )`                                        | Process arguments, then each file or stdin. Return the worst status.                |
| `process_arguments( @args )`                           | Getopt::Long set up like getopt_long. Return a status, or the files.                |
| `_getopt_long_message( $warning, $posixly_correct )`   | Turn a Getopt::Long warning into getopt_long's message.                             |
| `set_option( $char, $value )`                          | One `case` of strings.c's switch, including the digit accumulation.                 |
| `_strtoimax( $value )`                                 | The leading integer of a `-n` value, as C's `strtoimax` reads it.                   |
| `usage()`                                              | Print the usage text on stderr, return `EX_FAILURE`.                                |
| `version()`                                            | Print `strings VERSION (PerlPowerTools on Perl PERL_VERSION)`, return `EX_SUCCESS`. |
| `warnx( $message )`                                    | Print `strings: MESSAGE` to the error handle.                                       |
| `input_fh()`, `output_fh()`, `error_fh()`              | A handle from `new`'s arguments, or `STDIN`, `STDOUT`, or `STDERR`.                 |
| `output( @text )`, `error( @text )`                    | Print to the output or error handle. `error` flushes output first.                  |
| `handle_file( $name )`                                 | Skip a directory, open with `binmode`, report a failure, call `handle_elf`.         |
| `handle_elf( $fh, $name )`                             | Scan the whole file, or each ELF section to scan, or report an error.               |
| `elf_sections( $fh )`                                  | libelf's checks: `binary`, `error`, or `sections` with offsets and sizes.           |
| `_section_header( $fh, $big_endian, $is_64, $offset )` | The type, size, offset, and `SHF_ALLOC` bit of one section header.                  |
| `_unpack_fields( $big_endian, $bytes, @sizes )`        | Unsigned 2, 4, or 8 byte fields in either byte order, without Perl 5.10.            |
| `_read_at( $fh, $offset, $length )`                    | Exactly LENGTH bytes at OFFSET, or undef.                                           |
| `find_strings( $fh, $name, $offset, $size )`           | The two-loop scanner from strings.c, reading in blocks, within a section.           |
| `next_unit( $reader )`                                 | One unit in the current encoding, with whether it's printable.                      |
| `is_printable( $value )`                               | Tab or 0x20 to 0x7E, and also bytes over 127 with `-e S`.                           |
| `format_prefix( $name, $offset )`                      | `NAME: ` with `-f`, then `%7d `, `%7o `, or `%7x ` with `-o` or `-t`.               |

`process_arguments` uses Getopt::Long (answered question 5). With
`bundling`, callbacks for `-0` to `-9` accumulate digits in order. Its
messages change only through a `__WARN__` handler, which
PROGRAMMING_STYLE.md otherwise rules out, so the handler is `local` to
the one call.

`run`'s options hashref lets tests pass handles for stdout and stderr,
the way `bin/bc` takes overrides through `new`.

## Options to support

| Option                    | Support? | Why                                                                   |
| ------------------------- | -------- | --------------------------------------------------------------------- |
| `-a`, `--all`             | yes      | Switches off ELF section scanning, or does nothing until that exists. |
| `-e`, `--encoding`        | yes      | `unpack` with `C`, `n`, `v`, `N`, and `V` is all it needs.            |
| `-f`, `--print-file-name` | yes      | Simple.                                                               |
| `-h`, `--help`            | yes      | Simple.                                                               |
| `-n`, `--bytes`, `-N`     | yes      | Simple.                                                               |
| `-o`, `-t`, `--radix`     | yes      | Simple.                                                               |
| `-v`, `-V`, `--version`   | yes      | Ours: `strings VERSION (PerlPowerTools on Perl PERL_VERSION)`.        |
| ELF section scanning      | yes      | `unpack` on the ELF headers with libelf's checks (question 2).        |

Everything here is core Perl 5.8: `read`, `unpack`, `sprintf`,
`binmode`, and `File::Basename`.

## Implementation steps

Each step should leave `prove -l t/strings` passing, with that step's
`.todo` files deleted as their cases start to pass.

1. Write the modulino skeleton: metadata, package, constants, `run`,
   `new`, `_run`, and POD. Port the scanner from strings.c for 7-bit
   input, with `binmode` on every handle, stdin included. The 21
   passing cases must keep passing.
2. Write `process_arguments` and `set_option`: bundling, permuting,
   `--`, the digit options, `-n` checks with exit 64, and the
   getopt_long messages and usage text. Remove the `.todo` files for the
   `number_*`, `n_trailing`, `error_n_*`, `error_t_*`,
   `error_unknown_*`, `error_long_extra_argument`, `options_after_file`,
   and `help` cases.
3. Add the long options with prefix matching. Remove the `.todo` files
   for `*_long*` cases.
4. Add offsets with spaces and the last of `-o` and `-t` winning, plus
   `-f` with `{standard input}`. Remove the `.todo` files for `t_*`,
   `o*`, `long_*`, `multiple_files_t_d`, and `f_*`.
5. Add `-e`. Remove the `.todo` files for `e_*`.
6. Add `-v` and `-V`. Remove the `.todo` files for `version_*`.
7. Change file errors: the `'NAME': strerror` message, going on to the
   next file, and exit 1 at the end. Remove the `.todo` files for
   `error_nonexistent*` and `dash_is_a_file`, and the TODO in
   `t/strings/unreadable.t`.
8. Optionally, add ELF section scanning, with a small ELF fixture built
   with `pack` and cases with and without `-a`.
9. Finish the POD and add the new tests and data to `MANIFEST`.

## Answered questions

The maintainer answered these on 2026-12-11.

1. `-v`, `-V`, and `--version` print
   `strings VERSION (PerlPowerTools on Perl PERL_VERSION)`, such as
   `strings 0.001 (PerlPowerTools on Perl 5.42.1)`. The `version_*`
   cases match that format, not FreeBSD's `strings (...)`.
2. Without `-a`, scan only the ELF sections that FreeBSD scans, as in
   step 8, not whole files.
3. Copy the `-e b -e s` quirk: `-e s` and `-e S` keep the unit size
   from an earlier `-e`.
4. Follow FreeBSD for `POSIXLY_CORRECT`: no permuting, and
   `illegal option` for an unknown short option.
   `t/strings/posixly_correct.t` covers it.
5. Use Getopt::Long, not a hand-written getopt_long work-alike. The
   cost is a `local` `__WARN__` handler and three small differences in
   messages, listed in the POD's "DIFFERENCES FROM FREEBSD".
6. Skip a directory operand quietly on every platform, since Perl
   can't open a directory on Windows. FreeBSD finds nothing in one.
7. `MANIFEST` lists only the `t/strings` test files, not the data, as
   with `t/data/bc`.

## Open questions for the maintainer

1. Can someone with a FreeBSD system confirm the derived output,
   especially the usage text spacing and a directory operand?
