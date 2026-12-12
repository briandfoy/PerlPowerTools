# Consistent Pod (issue #3) Implementation Plan

**Goal:** Every program in `bin/` has the same required Pod sections,
in the same order and with the same heading names, and a test checks
this. `bin/factor` is the model.

**Issue:** https://github.com/briandfoy/PerlPowerTools/issues/3

**Out of scope:** `--help`/`-h`, Pod::Usage, and Getopt changes. The
issue discussion says these deserve their own ticket.

## Excluded programs

Do not work on these 11 programs. They are listed in
https://github.com/briandfoy/PerlPowerTools/issues/4#issuecomment-7302266053

- No author yet: `tar`, `tty`
- No license yet: `arch`, `dc`, `id`, `kill`, `mimedecode`,
  `strings`, `sum`, `whois`, `xargs`

That comment also lists `ppt`, but `ppt` is a regular program (paper
tape, by Mark-Jason Dominus), so it is in scope. Its metadata license
is still empty, so do not write its license section until one is
settled; it stays on the test's TODO list for that check.

Also do not work on `factor`, which will be handled separately. It is
still the model for the template, but nothing in this plan edits it.

## Survey of `bin/` (2026-12-11)

- All 127 files have a `=begin metadata` block with `Name`,
  `Description`, `Author` and `License`. NAME, AUTHOR and the license
  text come from that block, so nothing has to be guessed.
- `rot13`, `perldoc` and `perlpowertools` have no `=head1` at all.
- There are 43 different `=head1` names. Variants of the same thing:
  - `COPYRIGHT` (10), `COPYRIGHT INFORMATION`, `AUTHOR and COPYRIGHT`,
    `LICENSE AND COPYRIGHT`, `LICENSE`, `LICENCE`, beside the usual
    `COPYRIGHT and LICENSE` (75)
  - `AUTHORS` beside `AUTHOR`
  - `TODO` and `TO DO`
  - `EXIT VALUES` beside `EXIT STATUS`
  - `RETURNS` and `RETURN VALUES`
  - `HISTORY`, `REVISIONS` and `REVISION HISTORY`
  - `COMPATABILITY`, a misspelling of `COMPATIBILITY`
- `tee` puts OPTIONS as a `=head2` under DESCRIPTION.
- In `factor`, the metadata says `License: perl`, but the Pod's
  license text is a different permissive statement. Other programs may
  have the same mismatch.
- `t/990.pod.t` (Test::Pod, run at install time) and `xt/pod.t` only
  check that the Pod is valid, not how it is organized.
- `bin/ar.bak` looks like a leftover file.

## Proposed template

- Required, in this order: NAME, SYNOPSIS, DESCRIPTION, AUTHOR,
  COPYRIGHT and LICENSE.
- Optional: OPTIONS, ENVIRONMENT, FILES, EXIT STATUS, EXAMPLES,
  DIAGNOSTICS, STANDARDS, NOTES, CAVEATS, BUGS, SEE ALSO, HISTORY.
  When present, they go between DESCRIPTION and AUTHOR, in that order.
- NAME line: `prog - <metadata Description>`.

## Tasks

Work on a new branch from `master`, such as `docs/pod-consistency`.
Each task ends with `prove` passing and a commit, with every commit
message line under 70 characters.

- [ ] **Task 1: Structure test.** Write `xt/pod-structure.t`. For each
  program it checks:
  - the required headings are present and in order
  - no `=head1` names fall outside the allowed list
  - NAME matches `/^\Qprog\E - \S/`

  An `@excluded` list holds the excluded programs above, including
  `factor`, which the test skips completely. A separate TODO list
  holds programs that don't pass yet but will be fixed, so the test
  passes from the start. No
  failing test is dropped, and each later task shrinks the TODO list.
- [ ] **Task 2: Rename heading variants** to the canonical names.
  This is mechanical, with no change to content.
- [ ] **Task 3: Add missing AUTHOR and COPYRIGHT and LICENSE
  sections**, using only the metadata `Author` and `License` fields.
  If the metadata and the existing Pod disagree, stop and ask. Commit
  about 10 programs at a time.
  - Missing AUTHOR (15): `tee`, `file`, `test`, `deroff`, `from`,
    `comm`, `date`, `rot13`, `time`, `ching`, `perldoc`, `clear`,
    `uuencode`, `ar`, `perlpowertools`
  - Missing a license heading (23): `tee`, `mkfifo`, `ping`, `test`,
    `sort`, `uudecode`, `fmt`, `date`, `uname`, `deroff`, `from`,
    `ed`, `comm`, `colrm`, `diff`, `rot13`, `clear`, `perldoc`,
    `tsort`, `uuencode`, `asa`, `fold`, `perlpowertools`
- [ ] **Task 4: Add missing SYNOPSIS sections** to `from`, `rot13`,
  `comm`, `perldoc`, `uuencode`, `perlpowertools`. Write each one from
  the program's real `usage()` and option parsing, and check it by
  running the program with a bad option.
- [ ] **Task 5: Write full Pod for `rot13` and `ppt`**, and settle how
  to handle `perldoc` and `perlpowertools`. For `ppt`, the SYNOPSIS is
  `ppt [-d] [file ...]`, `-d` decodes paper tape back to bytes, and the
  AUTHOR comes from its metadata.
- [ ] **Task 6: Reorder sections** to match the template, including
  moving `tee`'s `=head2 OPTIONS` up to a `=head1`.
- [ ] **Task 7: Finish up.** Empty the TODO list, leaving `@excluded`
  alone. Run `prove -r t xt`, then open a PR that references #3.

## Risks to check along the way

- Programs whose Pod comes after `__END__` rather than inline
- Programs with an `=encoding` line before NAME
- Programs with more than one author
- Programs whose Pod author differs from the metadata author
- `t/990.pod.t` must still pass after every edit

## Decisions (answered 2026-12-11)

1. The required list and the section order are accepted as written.
2. The canonical names are `COPYRIGHT and LICENSE` and `AUTHOR`, even
   when there are several authors. `AUTHORS` becomes `AUTHOR`.
3. The new test goes in `xt/`, as `xt/pod-structure.t`.
4. When the metadata `License` and the Pod license text disagree, stop
   and ask each time, and leave the existing text alone.
5. `perldoc` and `perlpowertools` are exempt: they go in `@excluded`,
   and Tasks 3 to 5 skip them. Leave `bin/ar.bak` alone.
6. One PR per task.
7. In metadata, `License: perl` means Perl's own terms ("the same
   terms as Perl itself"), not the short permissive PPT text.
8. Headings already in use that are not variants become allowed
   optional sections at fixed places: NOTES FOR PATCH SENDERS after
   NOTES; COMPATIBILITY, PORTABILITY and RESTRICTIONS after CAVEATS;
   TODO after BUGS; FURTHER READING after SEE ALSO; ACKNOWLEDGEMENTS,
   THANKS, TYPIST and VERSION after HISTORY, before AUTHOR.
9. A new COPYRIGHT and LICENSE section takes its holder and year from
   a `# Copyright` comment in the program when there is one; otherwise
   it says "This program is copyright by <metadata Author>." Then one
   line of terms: `perl` is "the same terms as Perl itself", `gpl` is
   "the terms of the GNU General Public License", `artistic2` is "the
   terms of the Artistic License 2.0", and `public domain` is "This
   program is in the public domain." with no copyright line.
10. Not yet: the license sections of `sort`, `fmt` and `fold` (their
   Pod says Artistic License, their metadata says perl) and of `test`
   (its comment says "the same terms as PPT itself"). They stay on
   the TODO list until settled.
11. Task 4 also adds a short DESCRIPTION, written from the code, to
   `from`, `comm` and `uuencode`, which had only NAME.
