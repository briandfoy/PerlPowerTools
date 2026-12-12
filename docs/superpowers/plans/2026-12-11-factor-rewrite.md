# factor Rewrite Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (brian chose native execution) to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reimplement `bin/factor` so it behaves exactly like FreeBSD's `factor`, including `-h` (hex output), hex input, arbitrary-size numbers and FreeBSD's quirks.

**Architecture:** One modulino, `bin/factor` (package `PerlPowerTools::factor`), with small subs: parse the options, parse each number the way FreeBSD's `convert_str2bn` does, trial-divide by the primes up to 65537, then hand any large composite cofactor to a line-for-line transcription of FreeBSD's `pollard_pminus1`. `run` returns an exit status instead of calling `exit`. The tests compare against output captured from the real FreeBSD binary.

**Tech Stack:** Perl 5.008+, core Math::BigInt, Test::More, `t/lib/common.pl` (`run_command`).

**Spec:** The "Behavior" section below. It comes from FreeBSD `usr.bin/factor/factor.c` and `usr.bin/primes/pr_tbl.c` (main branch, read 2026-12-11). Where this text and the captured FreeBSD output disagree, the output wins.

## Global Constraints

- Minimum Perl 5.008 (`Makefile.PL` MIN_PERL_VERSION). Core modules only, except that Math::BigInt uses the GMP backend when Math::BigInt::GMP can be loaded (brian's call). Check with `require` and pass `lib => 'GMP'`, not `try`, which old Math::BigInt lacks. Without GMP it silently uses the core pure-Perl backend.
- Every message starts with the literal program name `factor: `, never `$0`.
- Keep the modulino line, and keep `run($class, $fh, @args)` printing to `$fh`, because `t/factor/factor.t` calls it that way.
- Never commit. At each checkpoint, stop and ask brian to commit. Git commit lines stay under 70 characters.
- `t/data/factor/*.{args,stdin,stdout.txt,stderr.txt,exit}` come only from `t/data/factor/make-expected.sh` run on FreeBSD. Never edit them by hand.
- Drop any case that takes too long. The script removes cases that run over 10 s on FreeBSD. If a case takes over 10 s in `bin/factor`, delete its five files too and tell brian which ones.
- Metadata: `Author: brian d foy, briandfoy@pobox.com` and `License: artistic2`.

## Behavior

1. **Options.** BSD getopt with optstring `h`. Options end at the first non-option or at `--`. `-` alone is an operand. `-hh` is allowed. A bad option prints `factor: illegal option -- X` and then `usage: factor [-h] [value ...]` to stderr, and exits 1. A negative-looking operand such as `-5` is a bad option.
2. **Sources.** If operands remain, factor each one in order. Otherwise read stdin in raw mode, `LINE_MAX - 1` = 2047 bytes at most per piece, as `fgets` does. For each piece, skip leading spaces and tabs. Skip it if the next character is `\n` or it is empty. Otherwise parse the rest *including its newline*.
3. **Parsing (`convert_str2bn`).** Skip one leading `+`. Then:
   - A leading `-` is the error `negative numbers aren't permitted.`
   - A leading `0` is consumed. If `x` or `X` follows, consume it too and parse the rest as hex. If not, it is an error, so `0` and `010` both fail.
   - Otherwise, if `is_hex_str` is true, parse as hex, else as decimal.
   - `is_hex_str`: scan digits and the letters a-f/A-F until any other character. True if at least one letter was seen.
   - Hex and decimal parsing work like OpenSSL `BN_hex2bn`/`BN_dec2bn`: an optional `-`, then the longest run of valid digits. Zero digits is the error `REST: illegal numeric format.`, where REST is the string as it stands after the skipped `+`, `0` or `0x`. In stdin mode REST keeps its newline.
   - Every error prints `factor: MESSAGE` to stderr and exits 1 at once. Later numbers are not processed.
4. **Specials.** A value of 0 exits 0 at once, with no output. A value of 1 prints `1: 1`, even with `-h`.
5. **Header.** Decimal, or with `-h` a `0x` prefix plus UPPERCASE hex with no leading zeros, then `:`.
6. **Factors.** Print in this order:
   - Table primes (the 6543 primes 2..65537), ascending, repeated as they divide. Each prints as ` %d`, or with `-h` as ` 0x%x` in lowercase.
   - Then the cofactor `r` if `r > 1`. If `r < 65537**2` or `r` is prime, it prints as a *big* factor: ` %d`, or ` 0x` plus UPPERCASE hex. Otherwise its factors print as big factors in the order Pollard p−1 finds them, which need not be ascending.
   - Shortcut with identical output: you may stop trial division once `p*p > r`. Then print `r <= 65537` as a table prime (lowercase) and `r > 65537` as a big factor.
7. **Negative values** (only reachable as `0x-N`). Trial-divide `|v|` as usual. The leftover cofactor `c` (≥ 1) then prints once as a big factor with a minus sign, with no primality test and no Pollard. Examples: ` -1`, ` 0x-1`. Predicted: `0x-5` → `-5: 5 -1`. The data file decides.
8. **Pollard p−1** (`pollard_pminus1`). `rbase = 1`. *newbase:* `rbase += 1; i = 2; base = rbase`. Loop:
   - `base = base**i mod val`. If `base == 1`, go to *newbase*.
   - `x = gcd(base - 1, val)`. If `x != 1`:
     - If `x` is prime, emit `x`, else recurse on `x`.
     - `num = val / x`. If `num == 1`, return. If `num` is prime, emit `num` and return.
     - `val = num`.
   - `i += 1`.
9. **Exit status.** 0 at the end of the operands or at EOF, or on a 0 value. 1 on any error.

## Files

- Rewrite: `bin/factor` (code and POD).
- Create: `t/factor/freebsd.t` (data-driven harness).
- Create: `t/factor/units.t` (sub-level tests).
- Keep: `t/factor/factor.t` unchanged. It must still pass.
- Data: `t/data/factor/` (generated on FreeBSD by `make-expected.sh`).

## Review Focus

1. **Math::BigInt mutates its invocant** (`bmodpow`, `bdiv`, `bsub`). Pollard state gets corrupted unless you `copy`. Pinned by `pollard_three_large`, `pollard_prime_squared` (Task 4).
2. **CR bytes on stdin and the Windows `:crlf` layer.** `\r` must reach the parser. Pinned by `stdin_crlf` and `stdin_cr_line` (Task 2).
3. **Stdin lines over 2047 bytes** split into two numbers. Pinned by `stdin_long_line` (Task 2).
4. **Values past 2**64.** Never route through native integers. Pinned by `decimal_huge`, `mersenne_67` and `power_of_two_64` (Task 3).
5. **Output kept before an error.** Lines already factored must reach stdout before the error exits. Pinned by `error_stops_processing`, whose stdout is `6: 2 3` (Task 2).

---

### Task 1: FreeBSD data and the data-driven harness

**Files:**
- Data: `t/data/factor/*` (brian runs `sh t/data/factor/make-expected.sh` on FreeBSD and copies the directory back)
- Create: `t/factor/freebsd.t`

**Interfaces:**
- Produces: `t/factor/freebsd.t`, which later tasks run to check progress.

- [ ] **Step 1: Check the data.** `t/data/factor/freebsd-source.txt` must say `libcrypto: yes`. If not, stop: the build without OpenSSL has no Pollard and cannot go past 2**64. Every `NAME.args` must have a matching `.stdout.txt`, `.stderr.txt` and `.exit`. No `.exit` may be `124`; the script drops those cases.
- [ ] **Step 2: Write `t/factor/freebsd.t`.** Model it on the harness in `t/dc/` of the `test/dc` branch. Glob `t/data/factor/*.args` and sort. For each case, take `@args` from `lines("$base.args")` and stdin from `$base.stdin` read raw, or `''` if absent. Then call `run_command('bin/factor', \@args, $stdin)` and make three assertions: `is newlines($r->{stdout}), slurp("$base.stdout.txt")`, `is newlines($r->{stderr}), slurp("$base.stderr.txt")`, and `is $r->{exit}, (lines("$base.exit"))[0]`. Call `sanity_test('bin/factor')` first, and assert that the glob found at least 60 cases.
- [ ] **Step 3: Run it against the old `bin/factor`.** Run `prove -v t/factor/freebsd.t`. It should fail on, among others, `basic_one`, `hex_output_small`, `hex_input_prefix` and `error_negative`. It should pass on `basic_primes` and `basic_composites`. That proves the harness compares real data.
- [ ] **Step 4: Checkpoint.** Ask brian to commit.

### Task 2: Options, input parsing, the run loop and errors

**Files:**
- Modify: `bin/factor` (replace `run` and the old `factor` sub. Keep the old trial division for now, behind `factor_line`.)
- Create: `t/factor/units.t`

**Interfaces:**
- Produces:
  - `run($class, $fh, @args) -> $status`. The modulino line becomes `exit __PACKAGE__->run(\*STDOUT, @ARGV)`.
  - `parse_options(\@args) -> ($hex_flag, @operands)`. It dies `"illegal option -- X\n"` (`run` adds the usage line).
  - `is_hex_str($string) -> bool`
  - `leading_number($string, $radix) -> Math::BigInt|undef`, where `$radix` is 10 or 16. It is undef when there are no digits.
  - `parse_number($string) -> Math::BigInt`. It dies with `"negative numbers aren't permitted.\n"` or `"$rest: illegal numeric format.\n"`.
  - `factor_line($n, $hex) -> $line`, with a newline. Task 3 replaces the body.
  - `stdin_pieces($fh) -> list of pieces`. Each piece is at most 2047 bytes, and `:raw` is set.

- [ ] **Step 1: Write the failing unit tests in `t/factor/units.t`.** Load the code with `require_ok 'bin/factor'` and override `CORE::GLOBAL::exit` as `factor.t` does.
  - `is_hex_str`: `ff`, `1e5` and `12ab!` are true. `123`, `xyz` and the empty string are false.
  - `parse_number` returns these values: `+12`→12, `0xff`→255, `0XFF`→255, `ff`→255, `12xyz`→12, `'12 34'`→12, `12ab!`→4779, `0x-5`→-5, `0x0`→0.
  - `parse_number` dies with these messages:

    | Input   | Message                                      |
    |---------|----------------------------------------------|
    | `-5`    | `negative numbers aren't permitted.\n`       |
    | `+-5`   | `negative numbers aren't permitted.\n`       |
    | `0`     | `: illegal numeric format.\n`                |
    | `010`   | `10: illegal numeric format.\n`              |
    | `0x`    | `: illegal numeric format.\n`                |
    | `xyz`   | `xyz: illegal numeric format.\n`             |
    | `' 12'` | `' 12: illegal numeric format.'` plus `\n`   |
    | `"0\n"` | `"\n: illegal numeric format.\n"`            |

  - `parse_options`: `-hh 5` gives `(1, '5')`. `-- -5` gives `(0, '-5')`. `12 -h` gives `(0, '12', '-h')`. `-` gives `(0, '-')`. `-x` dies with `"illegal option -- x\n"`.
  - `stdin_pieces`: a 2100-byte line comes back as pieces of 2047 and 53 bytes.
- [ ] **Step 2: Run them to see them fail.** Run `prove -v t/factor/units.t`. Expect failures where subs are undefined.
- [ ] **Step 3: Implement the subs listed under Interfaces.** Follow Behavior items 1–4 and 9. `run` catches each `die`, prints `factor: $@` to STDERR and returns 1. For a bad option it also prints `usage: factor [-h] [value ...]\n`. A zero value returns 0. Read stdin from `STDIN` in `:raw` mode, never `<>`.
- [ ] **Step 4: Run the tests.** Run `prove -v t/factor/units.t t/factor/factor.t`. Both must pass. In `prove t/factor/freebsd.t`, every `error_*`, `option_*`, `zero_hex_exits` and `stdin_*` case must now pass, except those whose output needs Task 3 formatting (`stdin_hex_flag`, `stdin_long_line`, `stdin_uint64_max`).
- [ ] **Step 5: Checkpoint.** Ask brian to commit.

### Task 3: Prime table, trial division and output formatting

**Files:**
- Modify: `bin/factor` (delete `@primes`, `@gaps`, `$pinit`, `$circ`, and replace the body of `factor_line`)
- Modify: `t/factor/units.t`

**Interfaces:**
- Consumes: `factor_line($n, $hex)` from Task 2.
- Produces:
  - `table_primes() -> list`: the 6543 primes 2..65537, made by a sieve on first use and cached.
  - `format_header($n, $hex) -> $string`
  - `format_small($p, $hex) -> $string`, with a leading space
  - `format_big($n, $hex) -> $string`, with a leading space
  - `is_probable_prime($n) -> bool` (a stub in this task that returns true; Task 4 makes it real)
  - `pollard_pminus1($n) -> list of Math::BigInt` (a stub here that dies `"not yet"`)

- [ ] **Step 1: Write the failing unit tests.**
  - `table_primes()` has 6543 entries, and the last one is 65537.
  - `format_header(255, 1)` is `0xFF`. `format_header(255, 0)` is `255`. `format_header(-5, 1)` is `0x-5`.
  - `format_small(229, 1)` is `' 0xe5'`.
  - `format_big(786433, 1)` is `' 0xC0001'`. `format_big(-1, 0)` is `' -1'`.
  - `factor_line` gives these lines:
    - `factor_line(2748, 1)` → `"0xABC: 0x2 0x2 0x3 0xe5\n"`
    - `factor_line(1, 1)` → `"1: 1\n"`
    - `factor_line(18446744073709551615, 0)` → `"18446744073709551615: 3 5 17 257 641 65537 6700417\n"`
- [ ] **Step 2: Run them to see them fail.** Run `prove -v t/factor/units.t`.
- [ ] **Step 3: Implement the subs, following Behavior items 4–7.** Use the sqrt shortcut. Do all arithmetic in Math::BigInt. Make uppercase hex from `as_hex`: strip `0x`, then apply `uc`. A cofactor `r >= 65537**2` that isn't prime goes to `pollard_pminus1`.
- [ ] **Step 4: Run the tests.** Run `prove -v t/factor/units.t t/factor/factor.t`. In `prove t/factor/freebsd.t`, every case passes except `pollard_*`, `fermat_6`, `mersenne_67` and `hex_output_fermat_6`/`hex_output_pollard`. `time prove t/factor/` must finish in under 10 seconds.
- [ ] **Step 5: Checkpoint.** Ask brian to commit.

### Task 4: Primality test and Pollard p−1

**Files:**
- Modify: `bin/factor` (replace both stubs)
- Modify: `t/factor/units.t`

**Interfaces:**
- Consumes: `is_probable_prime` and `pollard_pminus1` from Task 3.
- Produces: final versions with the same signatures.

- [ ] **Step 1: Write the failing unit tests.**
  - `is_probable_prime` is true for 65539, 786433, 6700417, 2305843009213693951 and 761838257287. It is false for 4295360521, 51542032387, 3215031751 (a strong pseudoprime to bases 2, 3, 5 and 7) and 3825123056546413051.
  - `pollard_pminus1(51542032387)` returns `(786433, 65539)` in that order, unless the FreeBSD data says otherwise.
  - `pollard_pminus1(3378013260611593)` returns three factors whose product is the input.
- [ ] **Step 2: Run them to see them fail.** Run `prove -v t/factor/units.t`.
- [ ] **Step 3: Implement both subs.**
  - `is_probable_prime`: Miller–Rabin with the first 13 prime bases (2..41). That is deterministic below 3317044064679887385961981. For larger values, also test bases 43..97.
  - `pollard_pminus1`: transcribe Behavior item 8 exactly, recursion included, with `copy` before every mutating Math::BigInt call.
- [ ] **Step 4: Run the tests.** `prove -v t/factor/` must pass in full, all of `freebsd.t` included. Time each `freebsd.t` case. Drop any that takes over 10 s, as Global Constraints says.
- [ ] **Step 5: Checkpoint.** Ask brian to commit.

### Task 5: Documentation and version

**Files:**
- Modify: `bin/factor` (POD, `$VERSION`, metadata)

- [ ] **Step 1: Rewrite the POD.**
  - SYNOPSIS: `factor [-h] [number ...]`.
  - DESCRIPTION: the `-h` hex output (uppercase number and large factors, lowercase table factors), hex input rules (`0x`, bare a-f), `1: 1`, 0 stopping processing, stdin rules, and that large factors may be out of order.
  - Also add an EXIT STATUS section and a DIAGNOSTICS section that quotes both messages.
  - Note that it follows FreeBSD `factor`.
  - Set `$VERSION` to `'2.000'`. In the metadata block, set `Author: brian d foy, briandfoy@pobox.com` and `License: artistic2`.
  - AUTHOR section: `Written by brian d foy, based on FreeBSD factor.` COPYRIGHT section: `Copyright (c) 2026 brian d foy.`, then a blank line, then `This code is licensed under the Artistic License 2.` (the same wording as `bin/base64`).
- [ ] **Step 2: Verify.** Run `podchecker bin/factor` (expect "pod syntax OK") and `prove -lr t/factor/ t/` (expect all pass).
- [ ] **Step 3: Checkpoint.** Ask brian to commit.
