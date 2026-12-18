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

my @cases = (
	# -n and -r only go with -A, -G, -M, -P, -g, -p, or -u
	{ args => [ '-n' ] },
	{ args => [ '-r' ] },
	{ args => [ '-nr' ] },
	{ args => [ '-n', 'root' ] },
	{ args => [ '-r', 'root' ] },
	{ args => [ '-d', '-n' ] },
	{ args => [ '-s', '-r' ] },

	# only one of -A, -G, -M, -P, -g, -p, and -u
	{ args => [ '-ug' ] },
	{ args => [ '-u', '-g' ] },
	{ args => [ '-uG' ] },
	{ args => [ '-Gp' ] },
	{ args => [ '-gp', 'root' ] },
	{ args => [ '-pP' ] },
	{ args => [ '-uP' ] },
	{ args => [ '-GP' ] },
	{ args => [ '-AG' ] },
	{ args => [ '-Mu' ] },

	# -d and -s count against those too, and against each other
	{ args => [ '-ds' ] },
	{ args => [ '-du' ] },
	{ args => [ '-sG' ] },
	{ args => [ '-dp', 'root' ] },

	# -A, -M, and -c only describe the process, not a user
	{ args => [ '-A', 'root' ] },
	{ args => [ '-M', 'root' ] },
	{ args => [ '-c', 'root' ] },

	# the options come before the user lookup
	{ args => [ '-ug', $no_such_user ] },
	{ args => [ '-n', $no_such_user ] },
	{ args => [ '-c', $no_such_user ] },
	);

foreach my $case ( @cases ) {
	my @args = @{ $case->{args} };

	subtest "id @args" => sub {
		my $r = run_command( $program, \@args );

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
		is $r->{stdout}, '', 'nothing on stdout';
		is newlines( $r->{stderr} ), "id: illegal option -- $option\n$usage",
			'illegal option message and usage on stderr';
		};
	}

# getopt has no long options. It reads "--u" as the options "-" and
# "u", and "-" is not one of id's options, wherever it is in a bundle.
# macOS /usr/bin/id (Darwin 24.6.0) agrees.
foreach my $arg ( qw(--u -u- --help) ) {
	subtest "id $arg" => sub {
		my $r = run_command( $program, [ $arg ] );

		is $r->{exit}, 1, 'exit status is 1';
		is $r->{stdout}, '', 'nothing on stdout';
		is newlines( $r->{stderr} ), "id: illegal option -- -\n$usage",
			'illegal option message and usage on stderr';
		};
	}

# FreeBSD ignores everything after the first user. This id rejects it
# instead, which is PerlPowerTools' own choice. That comes before the
# user lookup, and options stop at the user, so an option after it is
# an extra argument too.
my @extras = (
	{ args => [ 'root', 'nobody' ],             extra => 'nobody' },
	{ args => [ 'root', 'nobody', 'daemon' ],   extra => 'nobody' },
	{ args => [ '-u', 'root', 'nobody' ],       extra => 'nobody' },
	{ args => [ '-G', '--', 'root', 'nobody' ], extra => 'nobody' },
	{ args => [ $no_such_user, 'nobody' ],      extra => 'nobody' },
	{ args => [ '-u', 'root', '-n' ],           extra => '-n'     },
	);

foreach my $case ( @extras ) {
	my( $args, $extra ) = @{ $case }{ qw(args extra) };

	subtest "id @$args" => sub {
		my $r = run_command( $program, $args );

		is $r->{exit}, 1, 'exit status is 1';
		is $r->{stdout}, '', 'nothing on stdout';
		is newlines( $r->{stderr} ), "id: extra argument: '$extra'\n$usage",
			'extra argument message and usage on stderr';
		};
	}

done_testing();

sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r\n/\n/g;
	return $text;
	}
