# Reimplementation plan for sum (and cksum)

Status: done. bin/sum was rewritten from scratch in
briandfoy/PerlPowerTools#1104. This file now records what was built,
where it differs from the first plan, and what is still open.

bin/sum had an empty License in its metadata, so it got a new
implementation in the style of bin/bc: Author brian d foy, License
artistic2. The new code doesn't copy from the old bin/sum, since that
code had no license. That includes its literal CRC table; the new code
computes its tables from the polynomials.

The reference is FreeBSD's usr.bin/cksum, which provides both cksum and
sum. Where macOS differs, FreeBSD wins (see "macOS differs" below). The
one addition is -a, which FreeBSD doesn't have (see "Decisions").

## Tests

* t/sum/files.t runs each case in t/data/sum (NAME.args, with optional
  NAME.program, NAME.stdin, NAME.skip, and NAME.todo) and compares
  stdout, stderr, and the exit status. No .todo files are left.
* t/sum/large.t makes a 1 MiB + 1 byte file and a 16 MiB file at test
  time, since they are too big to keep in the repo.

A case whose NAME.program is `cksum` runs bin/cksum if it exists, and
otherwise a copy of bin/sum named cksum in a temporary directory.

t/data is only in the repo, not in the distribution, so files.t calls
skip_without_test_data() and skips without it. large.t makes its own
input, so it runs anywhere.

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
* OpenBSD's bin/md5/md5.c 1.99, for -a.

### Where the expected output came from

Every expected file in t/data/sum was captured from the macOS binaries,
run with the bare program name as argv[0], and then checked against
the FreeBSD source. FreeBSD and macOS agree on every case in the tests,
so no expected file had to be derived from the source instead.

The exceptions are -a and the usage message, which has -a in it. The
-a output follows OpenBSD, and its digests were checked with the macOS
md5 command.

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
which is also what bin/sum's `basename($0)` gives.

## macOS differs

These are the only differences found between macOS file_cmds and
FreeBSD. Neither changes any expected output in the tests.

* macOS's getopt messages use argv[0] as given, so running
  /usr/bin/cksum says `/usr/bin/cksum: illegal option -- x`, while its
  warnx() messages say `cksum:`. FreeBSD uses the short name for all
  of them. The tests run the programs by their bare names, where the
  two agree.
* Apple's cksum.c checks for errors writing stdout at the end and
  exits 1 with `PROG: stdout: strerror`. FreeBSD doesn't, and neither
  does bin/sum.

## What the rewrite fixed

| ID  | Old bin/sum                                               | Now                                                         |
| --- | --------------------------------------------------------- | ----------------------------------------------------------- |
| G1  | sum took -a and -o                                        | sum has no options, so every argument is a file             |
| G2  | `-` meant stdin                                           | `-` is a file named `-`                                     |
| G3  | open errors said `failed to open 'FILE': ERROR`           | `PROG: FILE: strerror`                                      |
| G4  | directories got `'DIR' is a directory`                    | the read fails: `PROG: DIR: Is a directory`                 |
| G5  | no -o 3                                                   | -o 3 is the CRC-32 that zlib uses                           |
| G6  | a bad -o said `-o expects 1 or 2`, with no usage          | `PROG: illegal argument to -o option` and the usage         |
| G7  | Getopt::Std's messages, and a long usage on stdout        | getopt's messages, and the usage on stderr                  |
| G8  | -a for sum and cksum                                      | -a for cksum only, in OpenBSD's style (see "Decisions")     |
| G9  | the CRC masked the length to 32 bits                      | the length goes past 2^32 (not tested; the files are big)   |
| G10 | `use integer` did signed arithmetic on 32-bit perls       | no `use integer`; masks with `& 0xffff` and `& 0xffffffff`  |
| G11 | no binmode on STDIN                                       | binmode on every handle                                     |
| G12 | read errors said `'FILE': ERROR`, and stdin was `'-'`     | `PROG: FILE: strerror`, and `stdin` for stdin               |
| G13 | cksum if the name matched /cksum/, else sum               | sum for `sum` or `sum` with an extension, else cksum        |

## Structure

One modulino, following bin/bc:

    package PerlPowerTools::sum;

    use constant EX_SUCCESS => 0;
    use constant EX_FAILURE => 1;
    use constant EX_USAGE   => 1;   # FreeBSD's usage() exits 1, not 2

    exit( __PACKAGE__->run(@ARGV) ) unless caller();

The first plan named the package PerlPowerTools::cksum. It is
PerlPowerTools::sum, after the file, and it has no outer labeled
block, since the file has only the one package.

Subroutines:

* `run( [ \%options ], @args )`: makes the object with `new`, calls
  `_run` in an eval, and turns anything that escapes into a message
  and EX_FAILURE. The options hash can set `program` (`sum` or
  `cksum`) so tests don't depend on `$0`.
* `new(%args)`: the program name (from `basename $0` unless given) and
  the exit status so far.
* `is_sum`: true when the program name is `sum`, or `sum` with an
  extension, such as `sum.pl` or `sum.bat`.
* `process_arguments(@args)`: for sum, every argument is a file. For
  cksum, -a and -o through `_getopts`. -a and -o together is a usage
  error. Returns the algorithm and the files, or nothing after it has
  printed the usage.
* `_getopts($spec, \%opts)`: Getopt::Std's getopts, with its warnings
  caught and turned into FreeBSD's getopt messages. It also stops
  Getopt::Std from answering --help and --version, which getopt treats
  as the unknown option `-`.
* `algorithm($name)`: a table from `1`, `2`, `3`, and `crc` to the
  checksum method and the block size (1024, 512, or none for bytes).
  A digest name gives the digest method, its module, and its label.
* `digests`: the names -a takes, with each one's module and the
  arguments to its new().
* `process_file($name)`: opens the file, or stdin when `$name` is
  undef, sets binmode, runs the checksum, and prints the line. On an
  error, `file_error` reports it and sets the exit status to
  EX_FAILURE, and the next file still gets its turn.
* `_each_chunk($fh, $code)`: reads 64 KiB at a time with sysread, and
  returns the byte count, or nothing if a read fails.
* `sum1`, `sum2`, `crc_posix`, `crc32`, `digest`: each takes a
  filehandle and returns the checksum and the byte count, or nothing
  if a read fails. The CRC tables are built once from their
  polynomials.
* `format_line($checksum, $length, $file)`
* `input_fh`, `output_fh`, `error_fh`, `output`, `error`, `usage`: like
  bin/bc's. `error` flushes stdout first. `usage` prints to stderr and
  returns EX_USAGE.
* POD with NAME, SYNOPSIS, DESCRIPTION, OPTIONS, EXIT STATUS, SEE
  ALSO, AUTHOR, and LICENSE.

### Options

* sum: none.
* cksum: `-o 1`, `-o 2`, and `-o 3`, which is everything FreeBSD has,
  and `-a`, which it doesn't.

-a takes a name in either case: `crc` (the same as no -a), md5, md6,
sha1, sha224 to sha512, sha3-224 to sha3-512, blake224 to blake512,
jh224 to jh512, haval256, md2, md4, or whirlpool. It prints in
OpenBSD's style, `MD5 (FILE) = DIGEST`, or only the digest for stdin.

A digest module loads only when its name is asked for. One that isn't
installed gets `PROG: the ALG algorithm needs MODULE, which is not
installed` and exit 1, with no usage. An unknown name gets
`PROG: unknown algorithm "NAME"` and the usage, as in OpenBSD.

The usage has -a in it:

    usage: cksum [-a alg | -o 1 | 2 | 3] [file ...]
           sum [file ...]

### Perl 5.8 and portability

* File::Basename, Getopt::Std, IO::Handle, constant, and Digest::MD5
  come with Perl 5.8, and they are in PREREQ_PM. The other Digest::
  modules are optional: Makefile.PL lists them as suggested runtime
  prerequisites in META_MERGE, which CPAN clients don't install by
  default. Digest::SHA comes with Perl 5.10 and later.
* No `use integer`. It masks with `& 0xffff` and `& 0xffffffff`, which
  works on 32-bit and 64-bit perls.
* The byte count is a plain number that can go past 2^32 (an NV is
  exact to 2^53), and it prints with `%.0f` rather than `%lu`, so
  32-bit perls print large sizes right. The block counts use `int()`.
* The length's bytes go into the POSIX CRC with `%` and `/` rather
  than `>>`, which a 32-bit perl can't do past 32 bits.
* sum2 adds each chunk with `unpack '%32C*'`, which is fast; sum1 and
  the CRCs go a byte at a time.
* binmode on every handle, including STDIN and STDOUT.

### .gitattributes and .gitignore

.gitattributes has

    t/data/sum/** binary

so a Windows checkout doesn't turn the `\n` in the input files into
`\r\n`, which would change their checksums and sizes.

.gitignore has `/bin/cksum`, so a bin/cksum link to bin/sum, made to
try cksum, doesn't get committed.

## Implementation

The first plan had seven steps, building the new code in bin/cksum and
then moving it into bin/sum. Instead, the rewrite replaced bin/sum in
one commit, and that removed every .todo file.

Step 7's bookkeeping came out smaller. With no separate bin/cksum,
.github/labeler.yml, lib/PerlPowerTools.pm, and bin/perlpowertools
already list sum and needed no change. MANIFEST lists t/sum/files.t
and t/sum/large.t. Changes has no entry yet.

## Decisions

These answer the first plan's open questions.

1. One file or two? Only bin/sum. It is cksum under any name but sum,
   so people who want cksum make a link or a copy named cksum.
2. Names with an extension: `sum.pl`, `sum.bat`, and the like run as
   sum, as Windows installs may need. Any other name is cksum.
3. -a stays, for cksum only, in OpenBSD's style, so nobody loses
   `cksum -a sha256`. sum has no options, as in FreeBSD, so
   `sum -a md5` now reads files named `-a` and `md5`.
4. `-` is a file, as in FreeBSD.
5. Option parsing uses Getopt::Std, as PROGRAMMING_STYLE.md asks, with
   its warnings caught and turned into FreeBSD's messages, rather than
   a hand-written parser.
6. sum_directory and cksum_directory are skipped on Windows, with
   NAME.skip files, rather than making Windows say `Is a directory`.
7. The .gitattributes line stays.

## Still open

* Changes has no entry for the rewrite.
* No test covers the message for a Digest:: module that isn't
  installed. A test would need a module that is sure to be missing,
  such as a subclass whose `digests` names one that doesn't exist.
* That message also covers a module that is installed but fails to
  load, and the real error from `require` is thrown away.
* Files larger than 4 GiB (G9) aren't tested.
* Digest::MD6 doesn't build on newer perls until its
  inc/Devel/CheckLib.pm gets a one-line fix upstream, so -a md6 works
  only with a patched build.
* Michael Mikonos suggested OpenSSL's format, `MD5(FILE)= DIGEST`, for
  -a, instead of OpenBSD's. It is still OpenBSD's.
