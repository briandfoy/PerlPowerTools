use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';

# Usage errors for id. These do not look up any user, so they work
# everywhere, including Windows. id checks its options before it looks
# at a user argument, so a bad combination is a usage error even with
# a user that does not exist.
#
# The reference is FreeBSD's id, read from source, since there is no
# FreeBSD id to run here:
#
#	usr.bin/id/id.c  freebsd-src 92a533ed1d3c81a772815f90cc9aff9237a4429c
#	                 (2025-11-02, "id: Fix WITHOUT_AUDIT build")
#	usr.bin/id/id.1  freebsd-src e09104dfb76a36b65a64bd315bd1520941c4beed
#	usr.bin/id/Makefile and share/mk/src.opts.mk (AUDIT defaults to
#	                 yes, so USE_BSM_AUDIT is on and usage() has -A)
#	lib/libc/stdlib/getopt.c  "%s: illegal option -- %c\n"
#
# From main() and usage(): every usage error prints the usage message
# below on stderr, nothing on stdout, and exits with 1. An unknown
# option first gets getopt's "illegal option" line. The rules are:
#
#	-c, -A, or -M with a user argument
#	more than one of -A -G -M -P -g -p -u, counting -d and -s too
#	-n or -r without one of -A -G -M -P -g -p -u
#
# These cases come from the FreeBSD source only: the usage text, -F
# as an unknown option, and anything with -c, -d, -s, or -M. macOS
# /usr/bin/id (Darwin 24.6.0) agreed on the rest, apart from its own
# usage text.

our $TODO;

my $program = 'bin/id';

sanity_test($program);

my $no_such_user = 'nosuchuser' . $$ . 'xyzzy';

my $usage = <<'USAGE';
usage: id [user]
       id -A
       id -G [-n] [user]
       id -M
       id -P [user]
       id -c
       id -d [user]
       id -g [-nr] [user]
       id -p [user]
       id -s [user]
       id -u [-nr] [user]
USAGE

my $usage_todo   = 'bin/id prints pod2usage text on stdout instead of the usage message on stderr';
my $alone_todo   = "bin/id allows -n and -r by themselves; $usage_todo";
my $combo_todo   = "bin/id adds a 'Choose only one' line; $usage_todo";
my $unknown_todo = "bin/id does not know this option; $usage_todo";

my @cases = (
	# -n and -r only go with -A, -G, -M, -P, -g, -p, or -u
	{ args => [ '-n' ],                  todo => $alone_todo },
	{ args => [ '-r' ],                  todo => $alone_todo },
	{ args => [ '-nr' ],                 todo => $alone_todo },
	{ args => [ '-n', 'root' ],          todo => $alone_todo },
	{ args => [ '-r', 'root' ],          todo => $alone_todo },
	{ args => [ '-d', '-n' ],            todo => $unknown_todo },
	{ args => [ '-s', '-r' ],            todo => $unknown_todo },

	# only one of -A, -G, -M, -P, -g, -p, and -u
	{ args => [ '-ug' ],                 todo => $combo_todo },
	{ args => [ '-u', '-g' ],            todo => $combo_todo },
	{ args => [ '-uG' ],                 todo => $combo_todo },
	{ args => [ '-Gp' ],                 todo => $combo_todo },
	{ args => [ '-gp', 'root' ],         todo => $combo_todo },
	{ args => [ '-pP' ],                 todo => $unknown_todo },
	{ args => [ '-uP' ],                 todo => $unknown_todo },
	{ args => [ '-GP' ],                 todo => $unknown_todo },
	{ args => [ '-AG' ],                 todo => $unknown_todo },
	{ args => [ '-Mu' ],                 todo => $unknown_todo },

	# -d and -s count against those too, and against each other
	{ args => [ '-ds' ],                 todo => $unknown_todo },
	{ args => [ '-du' ],                 todo => $unknown_todo },
	{ args => [ '-sG' ],                 todo => $unknown_todo },
	{ args => [ '-dp', 'root' ],         todo => $unknown_todo },

	# -A, -M, and -c only describe the process, not a user
	{ args => [ '-A', 'root' ],          todo => $unknown_todo },
	{ args => [ '-M', 'root' ],          todo => $unknown_todo },
	{ args => [ '-c', 'root' ],          todo => $unknown_todo },

	# the options come before the user lookup
	{ args => [ '-ug', $no_such_user ],  todo => $combo_todo },
	{ args => [ '-n', $no_such_user ],   todo => $alone_todo },
	{ args => [ '-c', $no_such_user ],   todo => $unknown_todo },
	);

foreach my $case ( @cases ) {
	my @args = @{ $case->{args} };

	subtest "id @args" => sub {
		my $r = run_command( $program, \@args );

		local $TODO = $case->{todo};
		is $r->{exit}, 1, 'exit status is 1';
		is $r->{stdout}, '', 'nothing on stdout';
		is newlines( $r->{stderr} ), $usage, 'usage message on stderr';
		};
	}

# getopt reports an unknown option with the program name and the
# option, then id prints its usage message. FreeBSD has no -F, which
# is macOS's option for the full name.
foreach my $option ( qw(x y F) ) {
	subtest "id -$option" => sub {
		my $r = run_command( $program, [ "-$option" ] );

		is $r->{exit}, 1, 'exit status is 1';

		local $TODO = "Getopt::Std says 'Unknown option'; $usage_todo";
		is $r->{stdout}, '', 'nothing on stdout';
		is newlines( $r->{stderr} ), "id: illegal option -- $option\n$usage",
			'illegal option message and usage on stderr';
		};
	}

done_testing();

sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r\n/\n/g;
	return $text;
	}
