# Reimplementing tar

bin/tar has no Author and an empty License in its metadata, so it
will be replaced by a new implementation in the style of bin/bc
(Author: brian d foy, License: artistic2). This plan covers what the
BSD tar does, where the current bin/tar differs, and how to build the
new one in steps that each pass tests.

## Sources

The reference is FreeBSD's tar: the libarchive bsdtar in freebsd-src
main, contrib/libarchive, which is libarchive 3.8.11
(`ARCHIVE_VERSION_ONLY_STRING` in libarchive/archive.h; releng/14.3
has 3.8.1). The source was read on GitHub (freebsd/freebsd-src, main):

* contrib/libarchive/tar/bsdtar.c: `main()`, `usage()`,
  `set_mode()`, `only_mode()`, the default archive, and the
  delayed-error exit
* contrib/libarchive/tar/read.c: `read_archive()`, `tar_mode_t()`,
  `tar_mode_x()`, `unmatched_inclusions_warn()`, and the extraction
  error line
* contrib/libarchive/tar/write.c: `tar_mode_c()`, `write_archive()`,
  `write_hierarchy()`, `copy_file_data_block()`
* contrib/libarchive/tar/util.c: `list_item_verbose()`,
  `edit_pathname()`, `strip_absolute_path()`,
  `warn_strip_leading_char()`, `set_chdir()`, `do_chdir()`
* contrib/libarchive/libarchive_fe/lafe_err.c: the `tar: ` prefix
  and the `: strerror` suffix
* contrib/libarchive/libarchive/archive_read_open_filename.c,
  archive_read_disk_posix.c, archive_write_disk_posix.c,
  archive_platform.h, and include/paths.h: the messages that come
  from the library, ARCHIVE_ERRNO_MISC (-1), and `_PATH_DEFTAPE`
  (`/dev/sa0`)

There's no FreeBSD system here, so t/data/tar/generate.pl ran
/usr/bin/tar on macOS 15, which is the same program at an older
version (`bsdtar 3.5.3 - libarchive 3.7.4 zlib/1.2.12 liblzma/5.4.3
bz2lib/1.0.8`). Where the two agree, the expected output is what
macOS printed. Where they differ, the generator writes what the
FreeBSD source prints, and the case gets a NAME.derived file naming
the source line (see "Expectations derived from source" below). The
man page /usr/share/man/man1/bsdtar.1 filled in option descriptions.

bsdtar_getopt.c wasn't read; the captured behavior covers it (the
bundled first word, missing option arguments).

## Tests

| File                   | What it covers                                                      |
| ---------------------- | ------------------------------------------------------------------- |
| t/tar/list.t           | t/data/tar/list: -t, -tv, stdin, patterns, gzip, and usage errors   |
| t/tar/create.t         | t/data/tar/create: -c into a file or stdout, -v, -C, -z, long names |
| t/tar/extract.t        | t/data/tar/extract: -x, -xv, -C, stdin, links, / and .. names       |
| t/tar/lib/harness.pl   | the input tree, archive and tree dumps, and the runner              |
| t/data/tar/generate.pl | makes the fixtures and the expected output (see Sources)            |

Each case is a NAME.args file with the expected NAME.stdout.txt,
NAME.stderr.txt, and NAME.exit beside it. Create cases add
NAME.archive.txt, a dump of the ustar headers and contents without
uid, gid, uname, and gname. Extract cases add NAME.tree.txt, a dump
of the extracted files. Times show as `fixture` (the fixture time,
2001-02-03 04:05:06 UTC) or `other`, so a test doesn't depend on when
it runs. A NAME.todo file turns a case's checks into TODO tests and
says why bin/tar fails it. NAME.unix skips a case on Windows (links,
absolute paths), NAME.unordered sorts entries that come in directory
order, and NAME.derived marks expected output taken from the FreeBSD
source rather than captured.

All runs use TZ=UTC0 and LC_ALL=C. The fixtures end in .ustar,
.ustar.gz, and .pax because .gitignore ignores `*.tar` and
`*.tar.gz`. The generator turns off macOS's AppleDouble `._` entries
and xattr pax headers (--no-mac-metadata, --no-xattrs, --no-acls,
--no-fflags) and dies if any archive it makes has `._` names,
`LIBARCHIVE.xattr`, `SCHILY.xattr`, or `com.apple` in it.

### Expectations derived from source

| Change from the macOS capture                         | FreeBSD source                                                          | Cases                                                                                                                                                          |
| ----------------------------------------------------- | ----------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| No period after "Error exit delayed..."               | tar/bsdtar.c `main()`                                                   | list_not_found, list_pattern_partial, list_double_dash, create_missing_file, extract_not_found, extract_dotdot, extract_dotdot_verbose, extract_hardlink_alone |
| No blank line after "could not chdir to"              | tar/util.c `do_chdir()`: `lafe_errc(1, 0, ...)`, no `\n` in the format  | create_chdir_missing, extract_chdir_missing                                                                                                                    |
| `Error opening archive: Failed to open 'FILE'`        | tar/read.c `read_archive()`, archive_read_open_filename.c `file_open()` | error_missing_archive, extract_missing_archive                                                                                                                 |
| `Error opening archive: Error reading 'DIR'`          | archive_read_open_filename.c `file_read()`                              | error_archive_is_directory                                                                                                                                     |
| No period after "Hard-link target ... does not exist" | archive_write_disk_posix.c `restore_entry()`                            | extract_hardlink_alone                                                                                                                                         |

Two of these rest on less than a verbatim read. The hard-link text
came from a summary of archive_write_disk_posix.c, which was too long
to fetch whole. For the directory case, archive_read.c wasn't read
far enough to prove that the read error survives format bidding; it
does on macOS ("Error reading fd 3"), so the FreeBSD text assumes the
same path with the newer wording.

Results against the current bin/tar with `prove -l t/tar`: all
files pass. 5 of 39 list cases pass outright (list_basic,
list_stdin_dash, list_gzip, list_gzip_flag_on_plain, list_dotdot).
The other 34 list cases, all 20 create cases plus the hand-written
absolute-path create test, and all 25 extract cases are TODO.

## BSD behavior summary

### Synopsis

```
tar [bundled-flags <args>] [<file> | <pattern> ...]
tar {-c} [options] [files | directories]
tar {-r | -u} -f archive-file [options] [files | directories]
tar {-t | -x} [options] [patterns]
```

### Options in scope

| Option     | Behavior                                                                                    |
| ---------- | ------------------------------------------------------------------------------------------- |
| -c         | Create an archive from the operands; directories recurse                                    |
| -t         | List entries to stdout; each -v adds detail                                                 |
| -x         | Extract entries; the umask applies to modes unless -p                                       |
| -f archive | Archive file; `-` is stdin or stdout. Without -f: $TAPE, then /dev/sa0 if it exists, or `-` |
| -v         | -t: long listing. -c and -x: `a NAME` or `x NAME` on stderr; -vv adds the long listing      |
| -z         | -c: gzip the output. -t and -x: allowed but ignored, since reading detects compression      |
| -C dir     | -c: position-dependent among the operands. -x and -t: chdir after opening the archive       |

### Exit status

bsdtar only uses 0 and 1 (`main()` returns `bsdtar->return_value`).

| Status | When                                                                                       |
| ------ | ------------------------------------------------------------------------------------------ |
| 0      | Success, including -t on empty stdin                                                       |
| 1      | Usage errors, mode conflicts, an unopenable or unrecognized archive, a failed -C           |
| 1      | Delayed: a pattern not found, a missing file on -c, a refused `..` member, a bad hard link |

A delayed error lets tar finish and then prints
`tar: Error exit delayed from previous errors` last (bsdtar.c
`main()`).

### Messages

lafe_err.c prints `tar: `, the message, `: strerror(code)` when the
code isn't 0, and a newline. The extraction errors in read.c skip the
prefix and print the entry name (or `x NAME` with -v), the library's
message, and `: strerror(archive_errno)`.

| Case                         | stderr                                                                      |
| ---------------------------- | --------------------------------------------------------------------------- |
| no mode                      | `tar: Must specify one of -c, -r, -t, -u, -x`                               |
| two modes (-x then -t)       | `tar: Can't specify both -t and -x` (the newer one first)                   |
| -z with -Z                   | `tar: Can't specify both -Z and -z`                                         |
| unknown option               | the usage message                                                           |
| missing option argument      | `tar: Option -f requires an argument`, then the usage message               |
| -c without operands          | `tar: no files or directories specified`                                    |
| missing archive              | `tar: Error opening archive: Failed to open 'FILE'`                         |
| not an archive               | `tar: Error opening archive: Unrecognized archive format`                   |
| archive is a directory       | `tar: Error opening archive: Error reading 'DIR'`                           |
| pattern not found            | `tar: NAME: Not found in archive`                                           |
| -c operand missing           | `tar: NAME: Cannot stat: No such file or directory`                         |
| -C to a missing directory    | `tar: could not chdir to 'DIR'`                                             |
| absolute member name         | `tar: Removing leading '/' from member names`, once per run                 |
| `..` member on -x            | `NAME: Path contains '..': Unknown error: -1` (`x NAME: ...` with -v)       |
| hard link without its target | `NAME: Hard-link target 'TARGET' does not exist: No such file or directory` |

The usage message:

```
Usage:
  List:    tar -tf <archive-filename>
  Extract: tar -xf <archive-filename>
  Create:  tar -cf <archive-filename> [filenames...]
  Help:    tar --help
```

### The -tv line

`list_item_verbose()` in util.c prints:

* the mode string with a type letter (`-`, `d`, `l`, `h` for a hard
  link) and a trailing space, then the link count (0 for ustar)
* the uname, or the uid if it's empty, left-justified in a width that
  starts at 6
* the gname (or gid) and the size, right-justified together in a
  width that starts at 13
* the date: `%b %e  %Y` if the time is more than half a year
  (365 * 86400 / 2 seconds) from now, otherwise `%b %e %H:%M`
* the name, then ` link to TARGET` for a hard link or ` -> TARGET`
  for a symlink

Both widths only grow, and stay grown for the rest of the listing
(list_wide_verbose).

### Edge cases

* Bundled first word: `tar tvf a.tar` works. The letters that take
  arguments (b, C, f, I, T, ...) take the next words in order.
* Option parsing stops at the first operand. `tar -tf a.tar x -v`
  treats `-v` as a pattern.
* A pattern matches the entry with that name or anything under it,
  with or without a trailing slash (`dir`, `dir/`). It doesn't match
  a partial name (`hel`). A repeated pattern lists the entry once.
* Reading detects gzip (and bzip2, xz, compress) whether or not -z
  is given; `-tzf plain.tar` works too.
* Writing to a regular file ends after the two zero blocks. Writing
  to stdout (`-cf -` or no -f) pads to a 10240-byte block, and with -z
  the padding comes after compression.
* bsdtar's default format is "restricted pax": ustar headers, and a
  `PaxHeader/NAME` extended header only for what ustar can't hold,
  such as a name component over 100 characters. A long path that
  splits at a `/` uses the ustar prefix field instead.
* Hard links: the second name for an inode becomes a type 1 entry
  with size 0.
* `-C dir a -C sub b`: relative -C paths stack, so `sub` is
  `dir/sub`.
* -c and -x strip a leading `/` with one warning. -t shows the name
  as stored.
* -x refuses names with `..` and keeps going, with a delayed error.
* -x replaces an existing file, even a read-only one, and replaces an
  empty directory with a file. Directory times are set at the end.
* Without -f, FreeBSD reads $TAPE, then /dev/sa0 if it exists
  (include/paths.h `_PATH_DEFTAPE`), then stdin or stdout. The stdin
  cases assume a machine without /dev/sa0.

## macOS differs

These are the ways the macOS /usr/bin/tar (libarchive 3.7.4) used for
the captures differs from FreeBSD's (3.8.11). bin/tar should follow
FreeBSD.

* Message wording: a period after "Error exit delayed from previous
  errors" and after the hard-link message; an extra blank line after
  "could not chdir to"; `tar: FILE: m: No such file or directory` for
  a missing archive; `Error reading fd 3` for a directory. The
  generator rewrites these (see "Expectations derived from source").
* On -c, macOS adds AppleDouble `._NAME` entries (copyfile) for files
  with extended attributes, and pax `LIBARCHIVE.xattr` and
  `SCHILY.xattr` records such as `com.apple.provenance`, unless given
  --no-mac-metadata and --no-xattrs. The FreeBSD source sets the same
  copyfile flag, but it does nothing off macOS.
* Without -f and $TAPE, macOS used stdin and stdout; bsdtar.c defines
  no `_PATH_DEFTAPE` fallback for `__APPLE__`, while FreeBSD tries
  /dev/sa0 first.
* The version string (`bsdtar 3.5.3 - libarchive 3.7.4 ...`), and
  `-h` printing the long help, aren't tested.

## Gap list

Where the current bin/tar differs, keyed to the TODO cases. Each
NAME.todo file has the specific reason.

| Gap                                                   | TODO cases                                                                                                               |
| ----------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| No -c at all ("-c not implemeted")                    | create/* (all 20), create.t "absolute path", error_create_no_files                                                       |
| No mode checks; -f is checked first                   | error_no_mode, error_verbose_only, error_two_modes_xt, error_two_modes_tc                                                |
| Usage and option errors come from Getopt::Std         | error_bad_option, error_f_no_argument, error_C_no_argument                                                               |
| No bundled first word                                 | list_bundled, list_bundled_verbose, extract_bundled, extract_bundled_verbose                                             |
| -f is required; no stdin default                      | list_stdin_default, list_stdin_empty, list_gzip_stdin, extract_stdin_default, extract_gzip_stdin                         |
| No -C                                                 | extract_chdir, extract_chdir_missing, error_C_no_argument                                                                |
| Operands ignored; no "Not found in archive"           | list_patterns, list_pattern_*, list_not_found, list_double_dash, extract_pattern_*, extract_not_found, extract_overwrite |
| -tv line format                                       | list_verbose, list_separate_options, list_absolute, list_wide_verbose, list_*_verbose                                    |
| ustar prefix field ignored                            | list_longname, list_longname_verbose, extract_longname                                                                   |
| pax headers listed and extracted as files             | list_paxname, list_paxname_verbose, extract_paxname                                                                      |
| Gzip only with -z or -Z                               | list_gzip_autodetect, extract_gzip_autodetect                                                                            |
| Any file reads as an archive; no checksum check       | error_not_an_archive                                                                                                     |
| Open errors worded differently                        | error_missing_archive, error_archive_is_directory, extract_missing_archive                                               |
| Directory entries opened as files; no directory times | extract_basic, extract_stdin_dash, extract_gzip, extract_verbose, extract_longname                                       |
| Links extracted as empty regular files                | extract_links, extract_links_verbose, extract_hardlink_alone                                                             |
| -xv prints a long listing to stdout                   | extract_verbose, extract_links_verbose, extract_dotdot_verbose                                                           |
| Leading `/` kept; `..` written outside the directory  | extract_absolute, extract_dotdot, extract_dotdot_verbose                                                                 |
| Can't replace a directory with a file                 | extract_file_over_dir                                                                                                    |

The tests don't cover these other problems:

* `-m` lowercases names with `_` prefixes (`Foo` to `_foo`); BSD -m
  means "don't restore the modification time".
* `-Z` is treated as gzip; BSD -Z is compress(1).
* It warns "Binary due to ..." on stderr and uses `warn` without a
  newline, so messages have Perl line numbers.

## Draft issue: path traversal in -x

Not posted yet. The tests extract_absolute, extract_dotdot and
extract_dotdot_verbose cover it.

**Title:** tar: -x writes outside the current directory for .. and absolute paths

`tar -x` uses each entry's name from the archive header as the output path without checking it (`extract_entry` in `bin/tar`). An archive can therefore write anywhere the user can write:

- An entry named `../hello.txt` is written to the parent directory.
- An entry named `/tmp/x` keeps its leading `/` and is written to that absolute path.
- `make_dir` creates any missing directories along such a path first.
- An existing read-only file at that path is chmodded and unlinked before being replaced.

By default, FreeBSD's bsdtar strips a leading `/` from member names and refuses entries containing `..`; `-P` turns both protections off. `bin/tar` has no such checks and no `-P`.

Expected: match bsdtar. Strip leading `/`, skip entries with a `..` component with a warning, and allow both only with `-P`.

This is part of the planned tar rewrite, but it's a problem in the version that ships now.

_Written by Claude Opus 5.5._

## Proposed structure

Follow bin/bc:

```perl
package PerlPowerTools::tar;

use constant EX_SUCCESS => 0;
use constant EX_FAILURE => 1;
use constant EX_USAGE   => 1;   # bsdtar exits 1 for usage errors too

exit( __PACKAGE__->run(@ARGV) ) unless caller();

sub run {
	my $class = shift;
	my $run_options = ref $_[0] eq ref {} ? shift : {};
	my $self = $class->new( %$run_options );
	my $status = eval { $self->_run(@_) };
	...   # turn a caught error into a message and a status
	}
```

`new` holds the state: the mode, options, input and output handles
(`input_fh`, `output_fh`, `error_fh` methods as in bc, so tests can
swap them), the delayed-error flag, the -tv column widths, `now` (for
the six-month date rule, settable by tests), the umask, the hard-link
map, and the directories whose times wait until the end.

| Subroutine            | Job                                                                         |
| --------------------- | --------------------------------------------------------------------------- |
| run, new, _run        | entry, state, dispatch to the mode                                          |
| expand_bundle         | turn a first word like `tvf` into `-t -v -f` with its arguments             |
| process_arguments     | Getopt::Long::Parser (bundling, no_ignore_case, require_order), mode checks |
| usage                 | the bsdtar usage message on stderr, returns EX_USAGE                        |
| warning, error, fatal | `tar: ` messages; warning sets the delayed-error flag                       |
| default_archive       | -f, then $TAPE, then /dev/sa0 if it exists, then `-`                        |
| open_input            | file or stdin, binmode, gzip detection and decompression                    |
| open_output           | file or stdout, gzip, the 10240-byte padding rule for non-files             |
| read_entry            | one entry: ustar header, checksum, prefix, pax `x`/`g`, GNU `L`/`K`         |
| skip_data, read_data  | the data blocks of an entry                                                 |
| matcher               | patterns, matching, and the "Not found in archive" report                   |
| mode_t                | list mode                                                                   |
| format_verbose        | the -tv line, with strmode and growing widths                               |
| mode_x                | extract mode                                                                |
| safe_path             | strip a leading `/` (warn once), refuse `..`                                |
| extract_entry         | file, directory, symlink, and hard link; replace what's there               |
| finish_directories    | set directory modes and times, deepest first                                |
| mode_c                | create mode: operands, positional -C, missing files                         |
| walk                  | recursion with opendir/readdir and lstat                                    |
| write_entry           | header, data, and padding for one item                                      |
| ustar_header          | pack the 512-byte header, split name and prefix, checksum                   |
| pax_header            | the `PaxHeader/NAME` entry for names ustar can't hold                       |

Use `local @ARGV` with Getopt::Long::Parser, as bc does, rather than
GetOptionsFromArray, which needs Getopt::Long 2.36 (Perl 5.8.8 has
2.35). In create mode, the operands loop handles `-C dir` and
`-Cdir` itself, since option parsing stops at the first operand.

## Options

| Option                             | Decision  | Why                                                                     |
| ---------------------------------- | --------- | ----------------------------------------------------------------------- |
| -c, -t, -x                         | support   | the core modes                                                          |
| -f, -v, -C                         | support   | in scope                                                                |
| -z                                 | support   | IO::Compress::Gzip if loadable (core since 5.10), else `gzip` as a pipe |
| -m                                 | support   | SUSv2 option, simple; fixes the current wrong meaning                   |
| -k, -O, -p, -P                     | maybe     | small, BSD options; ask the maintainer                                  |
| -r, -u                             | later     | need seeking and rewriting the end of an archive                        |
| -b, -w                             | later     | SUSv2 options, but rarely used outside tapes and interactive use        |
| -j, -y, -J                         | leave out | no bzip2 or xz in core Perl 5.8                                         |
| -Z                                 | leave out | no compress(1) LZW in core; at most detect it and say it's unsupported  |
| -s, -T, -X, -I                     | leave out | pattern substitution and file lists; possible later                     |
| --format, -o                       | leave out | write restricted pax (ustar plus pax headers when needed) only          |
| ACLs, xattrs, fflags, mac-metadata | leave out | no core interface                                                       |
| long options                       | leave out | the original BSD single-letter options only                             |

## Implementation steps

Each step removes the .todo files for the cases it fixes. Keep
everything else TODO until its step.

1. Modulino skeleton: package, `run`/`new`, constants, POD, and
   metadata. `expand_bundle`, `process_arguments`, mode conflicts,
   and the usage message. Port the current reading code unchanged.
   Cases: error_no_mode, error_verbose_only, error_two_modes_*,
   error_bad_option, error_f_no_argument, error_C_no_argument,
   list_bundled.
2. Input: default archive and stdin, open errors, gzip detection
   without -z, and rejecting non-archives by checksum. Cases:
   list_stdin_*, list_gzip_*, error_missing_archive,
   error_not_an_archive, error_archive_is_directory.
3. Header reader: ustar prefix, pax `x` and `g` records, GNU long
   names, type flags. Cases: list_longname, list_paxname.
4. Patterns and delayed errors. Cases: list_pattern_*,
   list_patterns, list_not_found, list_double_dash.
5. The -tv line. Cases: list_verbose, list_*_verbose,
   list_separate_options, list_absolute, list_wide_verbose,
   list_bundled_verbose.
6. Extract regular files and directories: parent directories, modes
   with the umask, file and directory times, replacing files and
   empty directories, `x NAME` on stderr, and -C. Cases:
   extract_basic, extract_verbose, extract_stdin_*, extract_gzip*,
   extract_chdir*, extract_pattern_*, extract_not_found,
   extract_overwrite, extract_file_over_dir, extract_longname,
   extract_paxname, extract_bundled*.
7. Extract links and the path checks: symlinks, hard links, leading
   `/`, and `..`. Cases: extract_links*, extract_hardlink_alone,
   extract_absolute, extract_dotdot*.
8. Create regular files and directories: ustar headers, recursion,
   positional -C, `a NAME` on stderr, missing operands, stdout and
   its padding. Cases: create_file, create_order, create_dir*,
   create_dot, create_verbose, create_bundled, create_stdout_*,
   create_chdir*, create_missing_file, create_no_files,
   error_create_no_files.
9. Create links and long names: symlinks, hard links by device and
   inode, the prefix split, pax headers, and absolute names. Cases:
   create_symlink, create_hardlink, create_longname, create_paxname,
   the create.t absolute-path test.
10. Create with -z, to a file and to stdout. Cases: create_gzip,
    create_gzip_stdout.
11. Finish: -m, POD for everything, and MANIFEST entries.

## Open questions

1. Some expected output passes along platform text: `Unknown error:
   -1` (FreeBSD's strerror(-1)) after the `..` refusal, and `No such
   file or directory` from strerror. Should bin/tar print these
   literally, or use Perl's `$!` text, which differs on Linux and
   Windows? Also, two FreeBSD messages were derived from less than a
   verbatim read (see "Expectations derived from source"); someone
   with a FreeBSD machine could confirm them.
2. Gzip on Perl 5.8: Compress::Zlib and IO::Compress are core only
   from 5.9.3 and 5.9.4. Is falling back to an external `gzip` (as
   libarchive does without zlib) acceptable, or should -z just fail
   on 5.8 with a clear message?
3. Should the writer produce pax headers for long names (as bsdtar
   does, and as create_paxname expects), or only ustar, failing names
   that don't fit?
4. Which BSD options beyond the scope (-k, -O, -p, -P, -r, -u, -b,
   -w, -T, -X, --exclude) should the new tar have?
5. Default archive: honor $TAPE, and /dev/sa0 when it exists, as
   FreeBSD does? On Windows there's no tape device, so it would always
   be stdin and stdout.
6. Directory order: bsdtar archives in readdir order, and the tests
   sort it. Should bin/tar keep readdir order or sort for
   reproducible archives?
7. On Windows, should -x skip symlinks and hard links with a warning,
   or copy the target? Owner names on -c aren't available there
   either.
8. Perl can't set a symlink's own time (no lutimes in core), so -x
   won't restore it. The tests don't check symlink times. Is that
   acceptable?
9. MANIFEST lists the t/ files. The new test data is about 520
   files. Add them all, or fold the small expected files into fewer
   files?
