# Reimplementation plan for sum (and cksum)

bin/sum has an empty License in its metadata, so it gets a new
implementation in the style of bin/bc: Author brian d foy, License
artistic2. The new code must not copy from the current bin/sum, since
that code has no license. That includes its literal CRC table; the new
code should compute its tables from the polynomials.

The reference is FreeBSD's usr.bin/cksum, which provides both cksum and
sum. Where macOS differs, FreeBSD wins (see "macOS differs" below).

The tests are already in place:

* t/sum/files.t runs each case in t/data/sum (NAME.args, with optional
  NAME.program, NAME.stdin, NAME.skip, and NAME.todo) and compares
  stdout, stderr, and the exit status.
* t/sum/large.t makes a 1 MiB + 1 byte file and a 16 MiB file at test
  time, since they are too big to keep in the repo.

The cksum cases run bin/cksum if it exists, and otherwise a copy of
bin/sum named cksum, since the current bin/sum acts like cksum when
its name has cksum in it.

## Sources

* FreeBSD usr.bin/cksum at revision
  e9ac41698b2f322d55ccf9da50a3596edb2c1800 (2024-07-15, the newest
  commit to touch that directory): cksum.c, sum1.c, sum2.c, crc.c,
  crc32.c, print.c, extern.h, cksum.1, and the Makefile. Also libc's
  stdlib/getopt.c, gen/err.c, gen/getprogname.c, and gen/setprogname.c
  at the same revision, for the messages. All read on GitHub.
* Apple file_cmds cksum/cksum.c (main branch), to find where macOS
  differs.
* /usr/bin/sum and /usr/bin/cksum on macOS 15.7.9. They are one file
  with two names (same inode, file_cmds-457.140.3).

### Where the expected output came from

Every expected file in t/data/sum was captured from the macOS binaries,
run with the bare program name as argv[0], and then checked against
the FreeBSD source. FreeBSD and macOS agree on every case in the tests,
so no expected file had to be derived from the source instead.

The checksums were also recomputed with a separate script written from
FreeBSD's sum1.c, sum2.c, crc.c, and crc32.c. Its tables match the
first entries of FreeBSD's tables, and every value in t/data/sum and
t/sum/large.t matches.

One case rests on more than cksum's source: sum_directory and
cksum_directory expect `Is a directory`, which assumes that FreeBSD's
read(2) on a directory fails with EISDIR. That is in the kernel, not in
the files read here.

## FreeBSD behavior

### Synopsis

    cksum [-o 1 | 2 | 3] [file ...]
    sum [file ...]

It is one program, and the Makefile links sum to cksum. main() takes
the part of argv[0] after the last `/` and compares it to exactly
`sum`. If it matches, the program runs as sum; any other name runs it
as cksum.

### Algorithms

| Program and option | Algorithm              | Size column                  |
| ------------------ | ---------------------- | ---------------------------- |
| sum                | 1: 16-bit BSD sum      | 1024-byte blocks, rounded up |
| cksum              | POSIX CRC (ISO 8802-3) | bytes                        |
| cksum -o 1         | 1: 16-bit BSD sum      | 1024-byte blocks, rounded up |
| cksum -o 2         | 2: System V sum        | 512-byte blocks, rounded up  |
| cksum -o 3         | 3: CRC-32, as in zlib  | bytes                        |

* Algorithm 1 (sum1.c): for each byte, rotate the 16-bit sum right by
  one bit, add the byte, and keep the low 16 bits.
* Algorithm 2 (sum2.c): add every byte into a uint32_t, so the sum
  wraps at 2^32. Then fold it twice: `(s & 0xffff) + (s >> 16)`.
* Algorithm 3 (crc32.c): the reflected CRC-32 table for 0xEDB88320,
  starting at ~0 and complemented at the end. The length is not part
  of it. An empty file is `0 0`. cksum.1's example gives `909783072 6`
  for "hello\n", as the tests do.
* The default CRC (crc.c): start at 0, run the MSB-first table for
  0x04C11DB7 over the bytes, then over the length's bytes, least
  significant first, then complement. An empty file is `4294967295 0`.

### Output

print.c prints `"%lu %jd"`: the checksum as an unsigned long, then the
size (off_t, so it isn't limited to 32 bits), then a space and the file
name if there is one, then a newline. The block counts are
`(len + 1023) / 1024` and `(len + 511) / 512`, so an empty file has 0
blocks and a 1-byte file has 1.

### Operands

* No operands: read stdin and print no file name.
* `-` is not stdin. It is a file named `-`. In cksum, getopt treats a
  lone `-` as an operand too.
* sum takes no options at all. It never calls getopt, so `-o`, `-a`,
  and `--` are file names.
* cksum uses `getopt(argc, argv, "o:")`, so `-o1` works, `--` ends the
  options, and the options stop at the first operand (`cksum FILE -o 2`
  opens files named `-o` and `2`). With more than one -o, the last one
  wins.
* A file that can't be opened or read gets `warn("%s", fn)`, which is
  `PROG: FILE: strerror`, and the program goes on to the next file.
  For stdin, the name in the message is `stdin`.
* A directory opens, and the read fails: `PROG: DIR: Is a directory`.

### Exit status and messages

| Situation                       | Exit | stderr                                        |
| ------------------------------- | ---- | --------------------------------------------- |
| Every file was read             | 0    | nothing                                       |
| A file can't be opened or read  | 1    | `PROG: FILE: strerror` for each one           |
| cksum: unknown option           | 1    | `cksum: illegal option -- x` and the usage    |
| cksum: -o without its argument  | 1    | `cksum: option requires an argument -- o` ... |
| cksum: -o other than 1, 2, or 3 | 1    | `cksum: illegal argument to -o option` ...    |

The "..." rows also print the usage. The usage goes to stderr, and it
has both programs, even when run as cksum:

    usage: cksum [-o 1 | 2 | 3] [file ...]
           sum [file ...]

Every message starts with `_getprogname()`, which is `__progname`. The
files read don't show where the C runtime sets it, but setprogname()
keeps only the part after the last `/`, and FreeBSD's startup code is
expected to do the same with argv[0]. The tests expect the bare name,
which is also what bin/sum's `$Program` gives.

## macOS differs

These are the only differences found between macOS file_cmds and
FreeBSD. Neither changes any expected output in the tests.

* macOS's getopt messages use argv[0] as given, so running
  /usr/bin/cksum says `/usr/bin/cksum: illegal option -- x`, while its
  warnx() messages say `cksum:`. FreeBSD uses the short name for all
  of them. The tests run the programs by their bare names, where the
  two agree.
* Apple's cksum.c checks for errors writing stdout at the end and
  exits 1 with `PROG: stdout: strerror`. FreeBSD doesn't, so the new
  code shouldn't either.

## Gaps in the current bin/sum

| ID  | Gap                                                                                      | TODO cases                                                       |
| --- | ---------------------------------------------------------------------------------------- | ---------------------------------------------------------------- |
| G1  | sum takes -a and -o; FreeBSD sum has no options, so they are file names                  | sum_option_o, sum_option_a, sum_dash_dash                        |
| G2  | `-` means stdin; FreeBSD opens a file named `-`                                          | sum_dash, cksum_dash                                             |
| G3  | open errors say `failed to open 'FILE': ERROR`, not `FILE: ERROR`                        | sum_missing, sum_missing_only, cksum_missing, cksum_option_after |
| G4  | directories get `'DIR' is a directory`, not `DIR: Is a directory`                        | sum_directory, cksum_directory                                   |
| G5  | no -o 3                                                                                  | cksum_o3, cksum_o3_sizes, large.t "cksum -o 3"                   |
| G6  | a bad -o says `-o expects 1 or 2` and has no usage                                       | cksum_o_bad                                                      |
| G7  | Getopt::Std's messages, and a long usage on stdout                                       | cksum_bad_option, cksum_o_missing_arg                            |
| G8  | an extra -a option (md5, sha*, and optional Digest modules)                              | cksum_option_a, sum_option_a                                     |
| G9  | the CRC masks the length to 32 bits, so 4 GiB files get the wrong size and CRC           | none (too big to test)                                           |
| G10 | `use integer` makes 32-bit perls do signed arithmetic                                    | none                                                             |
| G11 | no binmode on STDIN, which may matter on Windows (not checked there)                     | sum_stdin_binary would show it                                   |
| G12 | read errors say `'FILE': ERROR`, and stdin is `'-'`, not `stdin`                         | none                                                             |
| G13 | it is cksum if the name matches /cksum/, else sum; FreeBSD is sum only for exactly `sum` | none                                                             |

Every other case passes now: the three algorithms it has, block
rounding, empty input, stdin, binary data, multiple files, a name with
a space, the 32-bit wrap of -o 2, and repeated or attached -o.

## Proposed structure

One modulino, following bin/bc:

    package PerlPowerTools::cksum;

    use constant EX_SUCCESS => 0;
    use constant EX_FAILURE => 1;
    use constant EX_USAGE   => 1;   # FreeBSD's usage() exits 1, not 2

    exit( __PACKAGE__->run(@ARGV) ) unless caller();

Subroutines:

* `run( [ \%options ], @args )`: makes the object with `new`, calls
  `_run` in an eval, and turns anything that escapes into a message
  and EX_FAILURE. The options hash can set `program` (`sum` or
  `cksum`) so tests don't depend on `$0`.
* `new(%args)`: the program name (from `basename $0` unless given),
  the algorithm, and the exit status so far.
* `is_sum`: true when the program name is exactly `sum` (see the open
  question about extensions).
* `process_arguments(@args)`: for sum, every argument is a file. For
  cksum, a small hand-written getopt for the one option: `-o N`,
  `-oN`, `--`, stops at the first operand, a lone `-` is an operand,
  and the FreeBSD messages. Returns the algorithm and the files, or
  the usage status.
* `algorithm($name)`: a table from `1`, `2`, `3`, and `crc` to the
  checksum sub and the block size (1024, 512, or none for bytes).
* `process_file($name)`: opens the file, or stdin when `$name` is
  undef, sets binmode, reads it in chunks, and prints the line. On an
  error it reports it and returns EX_FAILURE.
* `sum1`, `sum2`, `crc_posix`, `crc32`: each takes a filehandle and
  returns the checksum and the byte count, or nothing if a read fails.
  The CRC tables are built once from their polynomials.
* `format_line($sum, $length, $block_size, $name)`
* `output`, `error`, `usage`: like bin/bc's. `error` flushes stdout
  first. `usage` prints to stderr and returns EX_USAGE.
* POD with NAME, SYNOPSIS, DESCRIPTION, OPTIONS, EXIT STATUS, AUTHOR,
  and LICENSE.

### Options to support

* sum: none.
* cksum: `-o 1`, `-o 2`, and `-o 3`, which is everything FreeBSD has.

### Options to leave out

* `-a` (md5, sha1, sha224 to sha512, sha3, blake, jh, haval256, md2,
  md4, whirlpool). FreeBSD doesn't have it; it comes from OpenBSD's
  cksum. Most of it isn't in core Perl 5.8 anyway: Digest::SHA first
  came with 5.9.3, and the others aren't core at all. Digest::MD5 is
  core, but that alone isn't a reason to keep it.

### Perl 5.8 and portability

* Core modules only: File::Basename, and Getopt::Std only if the
  maintainer would rather not hand-roll the option parsing.
* No `use integer`. Mask with `& 0xffff` and `& 0xffffffff`, which
  works on 32-bit and 64-bit perls.
* Keep the byte count as a number that can go past 2^32 (an NV is exact
  to 2^53), and print it with `%.0f` rather than `%lu`, so 32-bit perls
  print large sizes right. The block counts use `int()`.
* Feed the length bytes into the POSIX CRC with division rather than
  `>>`, which a 32-bit perl can't do past 32 bits.
* sum2 can add each chunk with `unpack '%32C*'`, which is fast; sum1
  and the CRCs go a byte at a time. large.t's 1 MiB file takes well
  under a second for each.
* binmode on every handle, including STDIN and STDOUT.

### Proposal: .gitattributes

The test work added one line to .gitattributes that nobody asked for:

    t/data/sum/** binary

It keeps a Windows checkout from turning the `\n` in the input files
into `\r\n`, which would change their checksums and sizes. It is in
the worktree but not committed. Keep it or drop it; that's the user's
call.

## Implementation steps

Each step leaves `prove -l t/sum` passing and removes the .todo files
it fixes. Since files.t uses bin/cksum when it exists, the new code can
start there while bin/sum stays as it is.

1. Write bin/cksum from scratch as the modulino above: metadata, POD
   outline, run/new, the default CRC, `-o 1`, `-o 2`, stdin, and the
   output format. Every cksum case that passes now still passes.
2. Error messages for files: `PROG: FILE: strerror` for open and read
   errors, `stdin` for stdin, and no -d check, so directories fail in
   the read. Removes cksum_missing, cksum_directory,
   cksum_option_after.
3. Option parsing: the hand-written getopt, the three FreeBSD
   messages, the usage on stderr, no -a, and `-` as a file name.
   Removes cksum_bad_option, cksum_o_missing_arg, cksum_o_bad,
   cksum_option_a, cksum_dash.
4. `-o 3`. Removes cksum_o3, cksum_o3_sizes, and the TODO in large.t.
5. The sum personality: when the name is `sum`, no options, every
   argument a file, algorithm 1. Check it by running the new code as
   sum (a temporary copy named sum).
6. Replace bin/sum with the new code (see the first open question).
   Removes sum_option_o, sum_option_a, sum_dash, sum_dash_dash,
   sum_missing, sum_missing_only, sum_directory.
7. Bookkeeping: MANIFEST, .github/labeler.yml, lib/PerlPowerTools.pm,
   the list in bin/perlpowertools, and Changes (mention that -a is
   gone).

## Open questions

1. One file or two? Each program must stand alone, so a bin/cksum
   means two copies of the same code. The choices:
   * bin/sum and bin/cksum with the same code and only the metadata
     Name different, picking the mode from the name, with a test that
     they match apart from that.
   * bin/cksum with everything, and a small separate bin/sum with only
     algorithm 1 and no options.
   * Only bin/sum, as now, and people who want cksum make a link.
2. FreeBSD runs as sum only when the name is exactly `sum`. Should the
   Perl version also accept `sum.pl`, `sum.bat`, and other names with
   an extension, as Windows installs may have? The current bin/sum
   does the opposite: it is sum unless the name contains `cksum`.
3. Dropping -a takes away `sum -a sha256` and the like from anyone who
   uses it. Is that fine, as long as Changes says so?
4. FreeBSD opens a file named `-` rather than reading stdin. Follow
   FreeBSD (the tests do), even though some other implementations
   treat `-` as stdin?
5. PROGRAMMING_STYLE.md asks for Getopt::Std or Getopt::Long, but
   neither prints FreeBSD's messages, and Getopt::Long's defaults also
   allow options after operands. Is a hand-written parser for the one
   option acceptable, or should it be Getopt::Std with its warnings
   caught and rewritten?
6. Opening a directory on Windows probably fails with a different
   error, so sum_directory and cksum_directory are skipped there.
   Should the Perl version say "Is a directory" on Windows too?
7. Keep the .gitattributes line (see the proposal above)?
