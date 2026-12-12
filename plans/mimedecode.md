# Reimplementing mimedecode

`bin/mimedecode` has an empty License in its metadata (Author: Nick
Ing-Simmons), so it gets a new core-only implementation by brian d foy
under artistic2. This plan covers the groundwork: the reference, the
tests in `t/mimedecode/files.t`, the gaps, and the order of work.

## The current program does not work at all

The current program is a 60-line wrapper around `MIME::Parser` from the
CPAN distribution MIME-tools. It subclasses the parser to override
`new_body_for`, so parts with a recommended file name are written to
disk and all other parts stay in memory.

It has been broken since commit 460169d (2023-06-16, "Individual test
directories for programs"). That commit replaced `use base
'MIME::Parser'` with `push @INC, 'MIME::Parser'`, where it meant
`@ISA`. Even with MIME-tools installed, every run dies:

    Can't locate object method "new" via package "PerlPowerTools::MIME::Parser" at bin/mimedecode line 46.

Without MIME-tools, it dies with "This program needs the MIME::Parser
module." and exits 2. `t/mimedecode/000.basic.t` only compiles the
program, so neither failure was caught.

## Choosing the reference

| Candidate                         | What it is                                                       | Verdict           |
| --------------------------------- | ---------------------------------------------------------------- | ----------------- |
| Debian `mimedecode` 1.9 (C)       | stdin-to-stdout filter that decodes text/* parts in place        | not used          |
| GNU `mimedecode`                  | does not exist                                                   | not available     |
| Python `mimedecode` (Broytman)    | another filter; its pages could not be reached                   | not used          |
| MIME-tools 5.509 (`MIME::Parser`) | the CPAN origin; the current program is a thin wrapper around it | **the reference** |

Sources:

* Debian: <https://sources.debian.org/src/mimedecode/1.9-4/mimedecode.c>.
  Its usage is `mimedecode [-h | -d <debug level>] < encoded_msg >
  decoded_msg`. It takes no file arguments, `-d` means debug level,
  `-h` logs headers, and it exits 1 on a bad option or parse failure.
  It never writes attachment files, so it does a different job, and
  its `-d` would clash with ours. The package is no longer in Debian
  sid (<https://packages.debian.org/sid/mimedecode>); the man page on
  manpages.debian.org returns 404.
* GNU: <https://www.gnu.org/software/> lists no mimedecode, and GNU
  mailutils (<https://mailutils.org/>) has no attachment extractor.
* MIME-tools: metacpan refused automated reads, so I read the
  installed source of MIME-tools 5.509 under
  `/System/Library/Perl/Extras/5.34/MIME/` on macOS. The line numbers
  below refer to that copy.

**The reference was runnable here.** `/usr/bin/perl` (5.34.1) has
MIME-tools 5.509. The default `perl` (5.42.1) does not. I captured
the expected output by running a scratch copy of `bin/mimedecode`
under `/usr/bin/perl`, with only line 24 changed to `our @ISA =
('MIME::Parser');`. In this document, "MIME-tools" means that
captured behavior.

### Reference synopsis and options

    mimedecode [-d directory] < file
    mimedecode [-d directory] file...

* `-d directory`: where to write files. The default is `.`. The
  directory must already exist.
* With no file arguments, it reads standard input. A file argument of
  `-` also means standard input, because `parse_open` uses two-argument
  `IO::File->new($expr)` (Parser.pm 1193-1201). So a file argument of
  `|cmd` would run a command; the reimplementation must not copy that.
* There are no other options. `Getopt::Std::getopts` warns about
  unknown ones, but the program ignores its return value and carries
  on.

### Reference exit status

| Situation                               | Exit | Output                                                 |
| --------------------------------------- | ---- | ------------------------------------------------------ |
| success, including "nothing to extract" | 0    | nothing                                                |
| unknown option                          | 0    | `Unknown option: x` on stderr, then reads input anyway |
| missing input file                      | 2    | `die` with Perl file and line; later files are skipped |
| `-d` directory missing                  | 2    | `die` from MIME::Body::File with Perl file and line    |
| MIME::Parser not installed              | 2    | `This program needs the MIME::Parser module.`          |

The 2 is `$!` (ENOENT) leaking through `die`, not a designed status.

### Reference behavior and edge cases

* **Which parts get written.** Only parts whose `recommended_filename`
  is defined: the first non-blank value of the Content-Disposition
  `filename` parameter, else the Content-Type `name` parameter
  (Head.pm 787-804). Parts without one, including a name of only
  blanks, are never written. MIME-tools would name those
  `msg-PID-N.ext`, but the wrapper's `new_body_for` keeps them in
  memory instead.
* **Name decoding.** RFC 2231 parameters (`name*=charset'lang'%XX`,
  `name*0`, `name*1*`) are joined and decoded (ParamVal.pm 266-305).
  RFC 2047 encoded words in the value are decoded too, through
  `MIME::WordDecoder` to UTF-8, even inside quoted strings. In quoted
  strings, a backslash escapes the next character, so `"..\..\x"`
  becomes `....x` and `"..\\..\\x"` becomes `..\..\x`.
* **Sanitizing ("evil" names, Filer.pm 358-436).** A name is evil if
  it is empty, has leading or trailing whitespace, is all dots, has a
  character outside `A-Za-z0-9-_+=.,@#$% ` and space, or is longer
  than 80 characters. An evil name is exorcised in this order:
  1. Keep only the part after the last `/` or `\`, and turn `[`, `]`,
     and `:` into `_`. If the result is good, use it.
  2. Otherwise, split it into root and extension, trim the
     whitespace, cut the root to 14 characters and the extension to
     3 (`dat` if the extension isn't `\w+`), and use that if it is
     good.
  3. Otherwise, %XX-escape the bad characters.

  If all three fail, the name is synthesized. So `../escape.txt`
  becomes `escape.txt`, `C:drive.txt` becomes `C_drive.txt`, and `..`
  becomes `...dat`.
* **Collisions (Filer.pm 467-482).** It never overwrites a file. It
  adds `-1`, `-2`, and so on before the first dot: `same.txt`, then
  `same-1.txt`; `exists.tar.gz`, then `exists-1.tar.gz`. The check is
  `-e`, so it can race.
* **Warnings.** MIME-tools is QUIET by default (Tools.pm 38, 108-112),
  so renames and exorcisms print nothing. An unknown
  Content-Transfer-Encoding still `warn`s `no decoder for x-made-up at
  .../Parser.pm line 789.` and saves the body undecoded.
* **Decoding.** It handles 7bit, 8bit, binary, base64,
  quoted-printable, and x-uuencode. Bodies are always written in
  binmode (Parser.pm 828), so the bytes come out exactly, CRs
  included.
* **Uuencode.** A `begin 644` block in a plain text body is not
  extracted (observed; `extract_uuencode` is off by default).
  Content-Transfer-Encoding `x-uuencode` is decoded.
* **Structure.** Nested multiparts are walked recursively.
  message/rfc822 parts are parsed, and their attachments are
  extracted (observed). Preamble and epilogue are ignored. The line
  break before a boundary belongs to the boundary, so `first file\n--b`
  writes `first file` with no newline.
* **Damaged input.** A missing closing boundary ends the last part at
  EOF, writes it, and exits 0. A multipart with no `boundary`
  parameter writes nothing and exits 0. Empty input exits 0.

## The tests

`t/mimedecode/files.t` follows `t/dc/files.t`. Each case in
`t/data/mimedecode/` is named by `NAME.stdout.txt` and can have
`NAME.eml` (the last file argument), `NAME.stdin`, `NAME.args` (where
`{data}` is the data directory's absolute path), `NAME.setup/` (files
to put in place first), `NAME.out/` (every file that should exist
afterward), `NAME.stderr.txt`, `NAME.exit`, and `NAME.todo`.

Each case runs in an empty `work/` directory inside a temporary
directory. The test compares stdout, stderr, the exit status, the
extracted file names, and each file's bytes. Anything that appears
next to `work/` escaped the output directory, and that fails the
case.

If `bin/mimedecode` can't handle empty input, every check is a TODO
whose reason gives the program's first line of stderr. Set
`MIMEDECODE_PROGRAM` to run the cases against another implementation.
To verify the expectations, point it at the `@ISA`-fixed copy and run
`/usr/bin/perl /usr/bin/prove t/mimedecode/files.t`. With MIME-tools,
all 24 MIME-tools-only cases pass outright; the 5 proposed cases fail
only on their proposed checks, as TODO. Of those 5, `unknown_encoding`
fails only its stderr check.

`.gitattributes` marks `t/data/mimedecode/**` as `-text`, so Windows
checkouts don't add CRs. `base64_attachment.out/bytes.bin` contains a
CR LF on purpose.

| Case                  | What it covers                                        | Expected output from        |
| --------------------- | ----------------------------------------------------- | --------------------------- |
| bad_option            | unknown option `-x`                                   | proposed (TODO)             |
| base64_attachment     | base64 binary part, preamble, epilogue                | MIME-tools                  |
| collision             | duplicate names, a pre-existing `exists.tar.gz`       | MIME-tools                  |
| empty_input           | empty stdin                                           | MIME-tools                  |
| filename_dots         | `filename=".."`                                       | MIME-tools                  |
| filename_encoded_word | RFC 2047 B and Q encoded-word names                   | MIME-tools                  |
| filename_rfc2231      | RFC 2231 `charset'lang'%XX` and continuations         | MIME-tools                  |
| filename_sources      | Content-Disposition beats Content-Type, unquoted name | MIME-tools                  |
| message_rfc822        | attachment inside a forwarded message/rfc822          | MIME-tools                  |
| missing_boundary      | multipart with no boundary parameter                  | MIME-tools                  |
| missing_file          | nonexistent file, then a good one                     | proposed (TODO)             |
| multipart_mixed       | three attachments, 7bit and base64                    | MIME-tools                  |
| multiple_files        | two file arguments                                    | MIME-tools                  |
| nested_alternative    | multipart/alternative inside multipart/mixed          | MIME-tools                  |
| no_filename           | no name, and an all-blank name                        | MIME-tools                  |
| not_mime              | RFC 822 message with no MIME headers                  | MIME-tools                  |
| option_d              | `-d out` that already holds a file                    | MIME-tools                  |
| option_d_missing      | `-d` names a directory that doesn't exist             | proposed (TODO)             |
| option_d_no_arg       | `-d` with no argument                                 | proposed (TODO)             |
| path_traversal        | `../`, `/tmp/`, `..\\..\\`, and `C:` names            | MIME-tools                  |
| quoted_printable      | soft breaks, `=3D`, `=20`, 8-bit `=E9`                | MIME-tools                  |
| stdin_dash            | `-` as a file argument                                | MIME-tools                  |
| stdin_input           | message on stdin, no arguments                        | MIME-tools                  |
| text_plain_named      | single-part body with a file name                     | MIME-tools                  |
| text_plain_single     | single-part text, no name                             | MIME-tools                  |
| truncated_multipart   | no closing boundary                                   | MIME-tools                  |
| unknown_encoding      | `Content-Transfer-Encoding: x-made-up`                | MIME-tools, stderr proposed |
| uuencode_cte          | `Content-Transfer-Encoding: x-uuencode`               | MIME-tools                  |
| uuencode_inline       | `begin 644` block in a plain body                     | MIME-tools                  |

## Gaps, keyed to TODO tests

| TODO             | Current or reference behavior                            | Planned behavior                                          |
| ---------------- | -------------------------------------------------------- | --------------------------------------------------------- |
| every case       | dies: MIME::Parser missing, and the `@ISA` bug           | core-only, so it runs everywhere                          |
| bad_option       | warns `Unknown option: x`, reads stdin, exits 0          | that warning, then the usage line, and exit 2             |
| option_d_no_arg  | treats the bare `-d` as `.`, exits 0                     | `Option d requires an argument`, usage, exit 2            |
| missing_file     | dies with a Perl location, exits 2, skips later files    | `mimedecode: FILE: $!`, goes on to the next file, exits 1 |
| option_d_missing | dies from MIME::Body::File with a Perl location, exits 2 | `mimedecode: DIR: $!` before reading input, exits 1       |
| unknown_encoding | `no decoder for x-made-up at .../Parser.pm line 789.`    | `mimedecode: NAME: unknown Content-Transfer-Encoding ...` |

The usage line in the tests is `usage: mimedecode [-d directory] [file
...]`.

## Proposed structure

Model it on `bin/bc`: `use strict; use warnings;`, no `use v5.12`
(`000.basic.t` can drop its 5.012 skip), and Perl 5.8 with core
modules only.

    package PerlPowerTools::mimedecode;
    use constant EX_SUCCESS => 0;
    use constant EX_FAILURE => 1;   # an input or output problem
    use constant EX_USAGE   => 2;
    exit( __PACKAGE__->run(@ARGV) ) unless caller();

* **`run( [\%run_options], @args )`.** Calls `new`, then
  `process_arguments`, and returns a status. It never `exit`s, so
  tests can call it directly. Errors go through `$self->error(...)`,
  which warns `mimedecode: ...\n` and remembers EX_FAILURE.
* **`new(%args)`.** Takes `output_dir`, `stdin` and `stderr`
  filehandles (for tests), and a `program` name.
* **`process_arguments`.** Uses `Getopt::Long::Parser` with a local
  `@ARGV`, like `bin/bc`. `Getopt::Long::GetOptionsFromArray` needs
  Getopt::Long 2.36, but Perl 5.8.8 has 2.35. Use `no_ignore_case` and
  `bundling`, accept `-d DIR` and `-dDIR`, and handle `--`.
* **Input.** Opens each file with three-argument `open` in `:raw`, or
  reads STDIN for `-` or no arguments, and slurps the message. Line
  endings can be LF or CRLF.
* **`parse_headers( \$text )`.** Unfolds continuation lines and
  returns an ordered list of name/value pairs plus the offset where
  the body starts.
* **`parse_params( $value )`.** Splits `type/subtype; a=b; c="d"`,
  handling tokens, quoted strings with `\` escapes, comments, and
  RFC 2231 (`*`, `*N`, `*N*`, charset and percent decoding). It
  returns a lowercase type and a hash of parameters.
* **`decode_words( $string )`.** RFC 2047 B and Q decoding to octets,
  with no charset conversion; see the open questions.
* **`walk( $headers, \$body, $depth )`.**
  * multipart/*: split on `--boundary` lines, allowing trailing
    whitespace, until `--boundary--` or EOF. The line break before
    each delimiter is dropped, and preamble and epilogue are ignored.
  * message/rfc822: recurse into the body.
  * Anything else is a leaf.

  Cap the depth (for example at 50) so nesting can't exhaust memory.
* **`decode_body( $cte, \$body )`.**
  * 7bit, 8bit, binary, or none: unchanged.
  * base64: `MIME::Base64::decode_base64`.
  * quoted-printable: `MIME::QuotedPrint::decode_qp`.
  * x-uuencode, uuencode, x-uue: a small `unpack 'u'` loop between
    `begin` and `end`.
  * Anything else: the raw body, plus a warning.
* **`recommended_filename( $headers )`.** Content-Disposition
  `filename`, then Content-Type `name`, skipping blank values.
* **`safe_filename( $name )`.** A port of `evil_filename` and
  `exorcise_filename` with the same character class and limits, so
  the expected file names match. When nothing can be salvaged, fall
  back to `msg-N.EXT` without the PID (see the open questions).
* **`unused_path( $dir, $name )`.** Inserts `-N` before the first dot,
  and creates the file with `sysopen` and `O_CREAT|O_EXCL`, retrying
  on EEXIST. Write with `binmode`. Use `File::Spec->catfile` only on a
  name that `safe_filename` has already reduced to one path element.
* **POD.** NAME, SYNOPSIS, DESCRIPTION (which parts get saved, how
  names are cleaned, collision naming), OPTIONS, EXIT STATUS, SEE ALSO
  (MIME-tools, RFC 2045, 2046, 2047, 2183, 2231), and AUTHOR. Metadata:
  `Author: brian d foy`, `License: artistic2`.

## Options

| Option            | Source                            | Decision                                                  |
| ----------------- | --------------------------------- | --------------------------------------------------------- |
| `-d directory`    | current program                   | keep; the directory must exist                            |
| `-`               | current program, via two-arg open | keep as an explicit "read stdin"                          |
| `--`              | Getopt convention                 | keep, so a file named `-d` can be read                    |
| `-h`, `-d level`  | Debian C filter                   | leave out; a different tool, and `-d` would clash         |
| uuencode scanning | `MIME::Parser` `extract_uuencode` | leave out; the program never turned it on (open question) |
| synthesized names | `MIME::Parser` `output_filename`  | leave out; the program never saved nameless parts         |
| `--help`, `-V`    | none                              | leave out, per PROGRAMMING_STYLE.md                       |

## Implementation steps

Each step should leave `prove -l t/mimedecode` passing, with
fewer TODOs as it goes.

1. Replace `bin/mimedecode` with a skeleton modulino: metadata, the
   package, exit constants, `run`, `new`, `process_arguments`, usage,
   and POD. Read all the input and extract nothing. This passes
   `bad_option`, `option_d_no_arg`, `empty_input`, `not_mime`,
   `text_plain_single`, `missing_boundary`, and `uuencode_inline`, and
   it clears the global TODO. Drop the 5.012 skip in `000.basic.t`.
2. Add the header parser and recommended file name, then write
   single-part named bodies with no decoding: `text_plain_named`,
   `stdin_input`, `stdin_dash`, `multiple_files` (partly).
3. Add `-d`, the output directory check, and per-file open errors:
   `option_d`, `option_d_missing`, `missing_file`.
4. Add the multipart walker: `multipart_mixed`, `nested_alternative`,
   `no_filename`, `truncated_multipart`, `filename_sources`.
5. Add the base64 and quoted-printable decoders: `base64_attachment`,
   `quoted_printable`, `multiple_files`.
6. Add uudecode and the unknown-encoding warning: `uuencode_cte`,
   `unknown_encoding`.
7. Add message/rfc822 recursion and the depth cap: `message_rfc822`.
8. Add RFC 2231 and RFC 2047 name decoding: `filename_rfc2231`,
   `filename_encoded_word`.
9. Add the filename sanitizer and the O_EXCL collision policy:
   `path_traversal`, `filename_dots`, `collision`.
10. Delete each `.todo` as its case passes. Add the new test files to
    MANIFEST (`t/data/mimedecode/*` isn't listed yet). Check the
    result under perl 5.8.9 (`/usr/local/perls/perl-5.8.9`).

## Open questions for the maintainer

1. **Error policy.** Is EX_FAILURE (1) right for a missing input file
   or output directory, and should the program go on to later files
   the way `cat` does? MIME-tools stops and exits 2 by accident.
   Should a missing `-d` directory be created instead?
2. **Usage and messages.** Is `usage: mimedecode [-d directory] [file
   ...]` the wording you want, and the unknown-encoding message in
   `unknown_encoding.stderr.txt`? Should collisions and exorcised names
   be reported on stderr? MIME-tools is silent about both.
3. **Non-ASCII names.** MIME-tools decodes names to UTF-8, then calls
   every non-ASCII name evil and %-escapes it. Keep that, which is
   portable and predictable, or write real UTF-8 names (with Windows
   trouble on 5.8)? No test covers this yet.
4. **Nameless parts and inline uuencode.** The program's description
   says "uudecode-like", but MIME-tools never extracted inline
   `begin 644` blocks or nameless parts. Keep that, or extract them as
   `msg-N.ext`?
5. **Name rules.** Keep MIME-tools' exact allowed characters and
   14.3 truncation, which gives odd names like `...dat`? Or prefer
   something simpler, and change those expected files?
