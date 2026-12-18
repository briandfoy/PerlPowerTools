# whois: where things stand and what's left

Branch `claude/whois-rewrite-ad3bf0`, PR
https://github.com/briandfoy/PerlPowerTools/pull/1102 ("DRAFT whois:
rewrite"). The branch was last pushed at dd015260.

## Uncommitted in the working tree

- `bin/whois`
  - the old globals (`%OPTION_HOST`, `@WHOISWHERE`,
    `@REFERRAL_PREFIXES`, `@ACTUALLY_ARIN`, `@RIRS`) are now methods
    (`option_hosts`, `whoiswhere`, `referral_prefixes`,
    `actually_arin`, `rirs`)
  - `env_value` reads `%ENV`
  - `run` keeps its options hash in the object as `run_options`
  - `_configure` is private; `new( args => [...] )` sets the object up
  - `names`, `port`, and `recurse` accessors
  - `server_for` is one `return do { if ... elsif ... }`
  - the `WHOIS:` block is gone
  - `trims_comments`, `is_leading_comment`, and `is_comment` are
    methods; the read loop in `whois()` is inline again
  - `open_connection` reports a failed connect as ETIMEDOUT through
    `POSIX::strerror`
- `t/whois/named_servers.t`: makes objects with `new` and checks
  what `server_for`, `port`, `recurse`, `query_line`, `find_referral`,
  `next_server`, `is_actually_arin`, and the comment methods return,
  without running whois
- `t/whois/files.t`: deleted (staged)
- `t/lib/whois_server.pl`: reports its own closed port
  (`ports: P0 P1 closed: C`) and fills `%CLOSED_PORT%`; `--set` is
  gone. Nothing uses it now that files.t is gone.
- `t/data/whois/*.stdout.txt`: 54 files have CR added to the lines
  that come from the servers, so they match whois's output byte for
  byte. `git diff --ignore-cr-at-eol` on them is empty.
- `plans/strings-followups.md`: untracked, not part of this work

## Rules brian has given for this code

- No global variables in bin/whois or its tests.
- A test subclass only overrides methods that PerlPowerTools::whois
  already has. It adds nothing to the interface, and the test does
  not add arguments to `new` or keys to `run_options` that the public
  interface does not support.
- A call to `run` looks like a real invocation: just the arguments.
- No `open3` (it doesn't work on Windows), no tied handles, no
  localized STDOUT or STDERR, no calls back into `main::`, and no
  environment variables to set up test cases.
- Test subclasses are named `Local::...` and hidden from PAUSE:

      package # hide from PAUSE
          Local::whois;

- Every group of tests is a subtest, including a foreach that runs
  tests, one iteration of it, and a bare scoping block.
- Load with `require_ok`; stop with
  `subtest ... or do { done_testing(); note ...; exit 255 };`.
- After `new`, check the result with `isa_ok` and the method under
  test with `can_ok`.
- TODO tests use `TODO: { local our $TODO = ...; }`, not
  Test::Builder.
- Name test files for the features they test.
- Compare output byte for byte; if whois prints `\r\n`, test for it.
- Apply fixes as they come, but wait for brian before each commit.

## Open work

1. A replacement for files.t, the 64 cases in `t/data/whois`
   (args, env, server0, server1, stdout.txt, stderr.txt or
   stderr.like, exit, queries, todo, source). The unsolved part:
   with the rules above, how a test subclass gets a case's server
   answers and environment, and how the test gets back the queries
   the fake servers received.
2. Decide what to do with `t/lib/whois_server.pl` and `t/data/whois`
   once that's settled. If the server script goes, take
   `whois_server.pl` back out of the two lists in `t/glob/glob.t`.
3. Update `plans/whois.md`, which still describes files.t (lines
   39-40 and 71) and the fake server.
4. mknos's PR comment: a refused connection is reported as ETIMEDOUT
   ("Connection timed out") because `open_connection` forces it.
   Other whois implementations print "Connection refused". The
   suggestion was to report the real `$!`. Not done.
5. Possibly split `named_servers.t` into feature-named files (server
   selection, query format, answer trimming, referrals), and decide
   whether `choose_server.t` folds into server selection.
6. Commit the bin/whois and named_servers.t changes once reviewed.

## Added 2026-12-18, at 71602018

Items 4 and 6 above are done (735b6cd4 reports the real error), and
nothing in "Uncommitted in the working tree" is uncommitted now,
except for `plans/strings-followups.md`.

### Coverage of bin/whois

All seven files in `t/whois` pass, on macOS with perl 5.42.1.

| Measure     | Covered | Total | Percent |
| ----------- | ------- | ----- | ------- |
| Statements  | 286     | 313   | 91.4%   |
| Branches    | 114     | 152   | 75.0%   |
| Conditions  | 41      | 61    | 67.2%   |
| Subroutines | 45      | 46    | 97.8%   |

Four of the missed statements, at the bottom of the file, aren't real
gaps: the program exits before it gets to them.

To measure it again, give each test file its own database, with

    PERL5OPT=-MDevel::Cover=-silent,1,-db,DIR/NAME,-select,bin/whois,-ignore,.

and add up the results by line with Devel::Cover::DB. Don't use the
total from one shared database or from `cover -write`. Some tests run
bin/whois and others load it, and Devel::Cover mixes up the lines when
it merges those: it gave 95.4% one way and 87.8% the other.

### To do: tests for what isn't covered

7. Following a referral in `whois()`: the second server, and the
   `# HOST` line before its answer. Only the methods are tested.
   `next_server` ignores a referral to the same host, even with
   another port, so two local servers need different names, such as
   `-R -h localhost` and a referral to `127.0.0.1:PORT`.
8. A referral with a port, `HOST:PORT`, and one with a bad port, in
   `find_referral`. The test for 7 could cover the first one.
9. Trimming the ARIN and RIPE comments in the read loop of `whois()`.
   Only the methods are tested. The host has to be ARIN's or RIPE's,
   so this can't run bin/whois against a local server.
10. `-S` during a lookup: the Nominet `-- ` line and the "Last
    update" notice shouldn't end the answer. Only the query is tested.
11. Error paths: a port over 65535 and an unknown service name (exit
    68), the empty name (exit 70, "no default whois server"), and an
    internal error (exit 70).
12. `_connect_inet`, the fallback for perls older than 5.20. It's the
    only subroutine that no test calls.

### To do: other things

13. `whois --help NAME` and `whois --version NAME` print Getopt::Std's
    message and then do the lookup. With BSD getopt, they're usage
    errors. `t/whois/usage.t` only tests them without a name. Decide
    whether to fix this.
14. The `t/whois/*.t` files aren't in MANIFEST. Decide whether they
    should be. `captures.t` and `run.t` need `t/data/whois`, which
    isn't in the distribution.
15. Run the whois tests on gmk (Windows) again. They last passed
    there at 2c7cdaef, before `queries.t` and `captures.t`.
