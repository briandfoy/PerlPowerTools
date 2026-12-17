use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';

# The server whois picks for a name when no option or environment
# variable names one. This is choose_server() and its whoiswhere[]
# table in FreeBSD's usr.bin/whois/whois.c at commit 0b8224d1
# (2023-11-27), and the expected values come from reading that source,
# since every server here is a real one: the first suffix that
# matches, ignoring case, wins, but only if the name is longer than
# the suffix. The last entry is the empty suffix for whois.iana.org,
# so only the empty name has no server, and then whois says "no
# default whois server" (t/data/whois/no_default_server checks that).
#
# These need a modulino with PerlPowerTools::whois->choose_server(NAME),
# which returns the hostname, or nothing for no server. The table
# entries can't be checked through the command line without the
# network.

my $program = 'bin/whois';
my $class   = 'PerlPowerTools::whois';

sanity_test($program);

my $rc = subtest 'load the modulino' => sub {
	local @ARGV;
	require_ok "./$program";
	can_ok $class, 'choose_server';
	};

unless( $rc ) {
	done_testing();
	note "No sense continuing without $class->choose_server\n";
	exit 255;
	}

# Each server and the names that go to it. Every name is also checked
# in lowercase, uppercase, and with only its first letter capitalized,
# since the match ignores case.
my %table = (
	'whois.arin.net'          => [ 'example-arin' ],
	'at.whois-servers.net'    => [ 'example-nicat' ],
	'no.whois-servers.net'    => [ 'example-norid' ],
	'whois.ripe.net'          => [ 'example-ripe' ],

	# Nominet does not refer to JANET, and .gov.uk goes there too
	'ac.uk.whois-servers.net' => [ 'example.ac.uk', 'example.gov.uk', 'x.ac.uk' ],

	'whois.iana.org'          => [
		'example.co.uk',

		# the name has to be longer than the suffix
		'-arin', '.ac.uk',

		# a suffix only counts at the end
		'example-arin.com', 'arinexample',

		# everything else asks IANA, which refers onward
		'example.com', 'example', '192.0.2.1', '2001:db8::1',
		'as64496', 'x', ' ',
		],
	);

subtest 'default servers' => sub {
	foreach my $server ( sort keys %table ) {
		subtest $server => sub {
			foreach my $name ( map { case_variations($_) } @{ $table{$server} } ) {
				is $class->choose_server($name), $server, "<$name> goes to $server";
				}
			};
		}
	};

subtest 'the empty name' => sub {
	my @got = $class->choose_server('');
	ok( ( @got == 0 or ( @got == 1 and ! defined $got[0] ) ), 'has no default server' );
	};

done_testing();

sub case_variations {
	my( $name ) = @_;
	my %seen;
	grep { ! $seen{$_}++ } ( lc $name, uc $name, ucfirst lc $name );
	}
