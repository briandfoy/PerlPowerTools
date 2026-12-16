# Verifying find -mtime on Windows (issue #12)

Issue: https://github.com/briandfoy/PerlPowerTools/issues/12

The issue links a 2006 perl.ppt message saying "hours seemed like
days". In 2024 kal247 commented that `find -mtime` works on Windows,
but gave no details. The goal is to show that with tests that run in
Windows CI, then close the issue.

## What the 2006 message says

Not read yet. www.nntp.perl.org returned HTTP 429 when I tried it on
2026-12-16. Step 1 is to read it, because it may name a case that
the steps below miss:

    https://www.nntp.perl.org/group/perl.ppt/2006/02/msg38.html

## How -mtime works

bin/find is a front end. It runs find2perl, then evals the program
find2perl prints. With App::find2perl 1.005 on Strawberry 5.40.0:

| find option   | generated test           |
| ------------- | ------------------------ |
| `-mtime +1`   | `(int(-M _) > 1)`        |
| `-mtime 2`    | `(int(-M _) == 2)`       |
| `-mmin -5`    | `(int(1440 * -M _) < 5)` |

`-M` is `($^T - mtime) / 86400`, the file's age in days as a float.
Truncating it with `int` gives POSIX's "rounded down to whole days"
rule. So the logic doesn't depend on the platform. Anything wrong on
Windows would come from the timestamps perl's `stat` reports, or from
how bin/find runs find2perl.

## Windows risks to check

1. **Timestamps shifted by DST.** Older Win32 perls got `stat` from
   the C runtime. For files on NTFS, that applied the *current* DST
   offset, so a file could appear an hour off when it was modified
   during the other DST season. An hour can push `int(-M _)` across a
   day boundary. I believe perl's native Win32 stat rewrite (around
   5.34) fixed this. Confirm the version in the perldelta files before
   relying on it.
2. **-ctime means creation time.** On Windows, `-C` and `(stat)[10]`
   give the creation time, not the inode change time. `-ctime` "works",
   but it means something different. Document this; don't test it as
   POSIX ctime.
3. **Access times aren't reliable.** NTFS updates last-access lazily
   or not at all (`fsutil behavior query disablelastaccess`). Tests
   should set atime with `utime` and never depend on reads updating it.
4. **Two perls on this machine.** In Git Bash, `perl` is MSYS perl
   5.38.2 (`$^O` is `msys`, POSIX-like `stat`). Native Windows is
   Strawberry 5.40.0 (`$^O` is `MSWin32`). The issue is about
   `MSWin32`, so run everything from PowerShell or cmd with Strawberry.
5. **A broken fallback in bin/find (fixed).** Lines 87-106 retry
   `-[acm]min` for find2perl releases that lacked those switches. The
   retry ran `system $find2perl, @ARGV` without `$^X`, so on Windows
   it failed with "is not recognized as an internal or external
   command". That's because `site\bin\find2perl` has no extension.
   It now uses `$^X`, like the first call on line 72. This was checked
   by pointing `FIND2PERL` at a stand-in that rejects `-mmin`.
   App::find2perl 1.005 added `-amin/-cmin/-mmin`, so with current
   find2perl the fallback never runs.
6. **`find` in PowerShell is a different program.** In PowerShell,
   `find` runs `C:\Windows\System32\find.exe`, a text search. The GNU
   find from Git for Windows is `C:\Program Files\Git\usr\bin\find.exe`.
   Always use full paths.

## Steps

### 1. Read the 2006 message

Fetch it again (see above). If it describes a specific command or
case, add that case to step 3.

### 2. Baseline on Strawberry

From PowerShell, in the repo:

    perl Makefile.PL
    gmake
    prove -b -v t/find/find.t

t/find/find.t only covers `-amin -50` and `-mmin +50`. Nothing tests
`-mtime` or `-atime` at day scale.

### 3. Add day-scale tests to t/find/find.t

Create files whose ages sit half a day away from whole-day
boundaries, so normal clock jitter can't flip a result. Set both
atime and mtime with `utime`:

| file      | age (days) | int(-M) |
| --------- | ---------- | ------- |
| `d0.txt`  | 0.5        | 0       |
| `d1.txt`  | 1.5        | 1       |
| `d2.txt`  | 2.5        | 2       |
| `d10.txt` | 10.5       | 10      |

Check against these expected results:

| args         | expected                     |
| ------------ | ---------------------------- |
| `-mtime 0`   | d0                           |
| `-mtime 1`   | d1                           |
| `-mtime +1`  | d2, d10                      |
| `-mtime -2`  | d0, d1                       |
| `-mtime +5`  | d10                          |
| `-atime +1`  | d2, d10                      |
| `-mtime 1 -o -mtime 10` | d1, d10           |

Run find through `"$^X" blib/script/find` as the existing tests do,
so the test uses the perl being tested.

### 4. DST test

Add a direct check that perl's `stat` returns what `utime` set, for
a time about 182 days ago (the other DST season):

    utime $t, $t, $file; is( (stat $file)[9], $t );

Add an `-mtime` case at that age as well (182.5 days, expect
`-mtime 182`). This only means something in a time zone that has
DST. GitHub's Windows runners use UTC, so run it locally in a DST
zone such as Central, and say in the test that UTC can't catch it.

### 5. Compare with GNU find

As a manual check, build a tree like the one in step 3 in a temp
directory. Then compare the output of both programs for every row of
the table:

    & 'C:\Program Files\Git\usr\bin\find.exe' $dir -type f -mtime +1
    perl blib\script\find $dir -type f -mtime +1

Paths will differ in slashes and possibly in order. Normalize both
before comparing, as `slash_fixup` and `sort` do in find.t. Do this
on NTFS. If a FAT32 or exFAT USB drive or VHD is handy, repeat there:
FAT stores mtime with 2-second resolution in local time, which is the
same kind of DST trap.

### 6. Windows CI

.github/workflows/windows.yml already installs Strawberry and runs
`make test`, so the new cases will run on Windows in every push and
PR. Check the run's output to see that they ran rather than skipped.
find.t skips everything when it can't find find2perl.

### 7. Close out

- If everything passes: comment on #12 with the perl version, the
  App::find2perl version, the tested cases and the GNU find
  comparison. Note the `-ctime` meaning, and the DST caveat for older
  perls if step 4 confirms it. Then close the issue.
- If anything fails: record the failing case in the issue, mark it
  TODO in find.t, and fix it (likely in bin/find, or by documenting a
  minimum perl).
- Either way, expand the RESTRICTIONS section of find's pod to cover
  `-ctime` and atime on Windows.
