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

our $TODO;

my $program = 'bin/whois';
my $class   = 'PerlPowerTools::whois';

sanity_test($program);

my $loaded = do {
	local @ARGV;
	my $ok = eval { require "./$program"; 1 };
	diag( "Could not load $program: $@" ) unless $ok;
	$ok;
	};
my $can    = $loaded && $class->can('choose_server');
my $reason = "$program is not a modulino with $class->choose_server yet";

{
local $TODO = $loaded ? undef : $reason;
ok $loaded, "$program loads as a modulino";
ok $can, "$class can choose_server";
}

my @table = (
	# handles
	[ 'EXAMPLE-ARIN',      'whois.arin.net'          ],
	[ 'example-arin',      'whois.arin.net'          ],
	[ 'EXAMPLE-NICAT',     'at.whois-servers.net'    ],
	[ 'EXAMPLE-NORID',     'no.whois-servers.net'    ],
	[ 'EXAMPLE-RIPE',      'whois.ripe.net'          ],
	[ 'Example-Ripe',      'whois.ripe.net'          ],

	# Nominet does not refer to JANET, and .gov.uk goes there too
	[ 'example.ac.uk',     'ac.uk.whois-servers.net' ],
	[ 'EXAMPLE.AC.UK',     'ac.uk.whois-servers.net' ],
	[ 'example.gov.uk',    'ac.uk.whois-servers.net' ],
	[ 'example.co.uk',     'whois.iana.org'          ],

	# the name has to be longer than the suffix
	[ '-ARIN',             'whois.iana.org'          ],
	[ '.ac.uk',            'whois.iana.org'          ],
	[ 'x.ac.uk',           'ac.uk.whois-servers.net' ],

	# a suffix only counts at the end
	[ 'EXAMPLE-ARIN.com',  'whois.iana.org'          ],
	[ 'ARINEXAMPLE',       'whois.iana.org'          ],

	# everything else asks IANA, which refers onward
	[ 'example.com',       'whois.iana.org'          ],
	[ 'example',           'whois.iana.org'          ],
	[ '192.0.2.1',         'whois.iana.org'          ],
	[ '2001:db8::1',       'whois.iana.org'          ],
	[ 'AS64496',           'whois.iana.org'          ],
	[ 'x',                 'whois.iana.org'          ],
	[ ' ',                 'whois.iana.org'          ],
	);

foreach my $row ( @table ) {
	my( $name, $expected ) = @$row;
	local $TODO = $can ? undef : $reason;
	my $got = $can ? eval { $class->choose_server($name) } : undef;
	is $got, $expected, "<$name> goes to $expected";
	}

{
local $TODO = $can ? undef : $reason;
my @got = $can ? eval { $class->choose_server('') } : ('no result');
ok( ( @got == 0 or ( @got == 1 and ! defined $got[0] ) ), 'the empty name has no default server' );
}

done_testing();
