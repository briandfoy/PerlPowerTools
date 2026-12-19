# PerlPowerTools

* in git commit messages, keep every line under 70 characters

* before running tests, build the repo with `perl Makefile.PL && make`;
  some tests run the programs from blib/script

* never push with `--force`; use `--force-with-lease` instead

* every module a program uses must be in PREREQ_PM in Makefile.PL,
  unless brian has noted it as an optional module

* Claude may commit when a person tells it to
