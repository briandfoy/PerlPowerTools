use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';
require './t/whois/lib/harness.pl';

# Most of what whois does depends on the name of the server: the
# options -a, -A, -b, -c, -f, -g, -i, -I, -k, -l, -m, -P, and -r pick
# real servers, the query changes for ARIN, DENIC, DK Hostmaster, and
# Verisign, the comments around ARIN and RIPE answers go away, and
# referrals between the regional registries (RIRs) have their own
# rules. None of that can run through the command line without the
# network, so these tests run PerlPowerTools::whois in this process
# with a subclass that sends every connection to a port on a fake
# server instead (see run_whois in t/whois/lib/harness.pl).
#
# That needs a modulino with these methods, which the plan in
# plans/whois.md describes:
#
#	PerlPowerTools::whois->run(ARGS)     returns the exit status
#	$self->open_connection(HOST, PORT)   returns (FH, CANONICAL_NAME)
#	$self->output_fh, $self->error_fh
#
# Every expected result here comes from reading the reference, current
# FreeBSD usr.bin/whois/whois.c at commit 0b8224d1 (2023-11-27), not
# from running a whois, since these are real servers. The macOS whois
# (adv_cmds-235) has the same code for all of this.

our $TODO;

my $program = 'bin/whois';
my $class   = 'PerlPowerTools::whois';

delete @ENV{ qw(WHOIS_SERVER RA_SERVER) };

sanity_test($program);

my $loaded = load_whois($program);
my $reason = "$program is not a modulino with $class->run and open_connection yet";
my $can    = $loaded && $class->can('open_connection');

{
local $TODO = $loaded ? undef : $reason;
ok $loaded, "$program loads as a modulino";
ok $can, "$class can open_connection";
}

TESTS: {
local $TODO = $can ? undef : $reason;

subtest 'options that pick a server' => sub {
	my @table = (
		[ [ '-a' ],        'whois.arin.net'        ],
		[ [ '-A' ],        'whois.apnic.net'       ],
		[ [ '-b' ],        'whois.abuse.net'       ],
		[ [ '-f' ],        'whois.afrinic.net'     ],
		[ [ '-g' ],        'whois.nic.gov'         ],
		[ [ '-i' ],        'whois.internic.net'    ],
		[ [ '-I' ],        'whois.iana.org'        ],
		[ [ '-k' ],        'whois.krnic.net'       ],
		[ [ '-l' ],        'whois.lacnic.net'      ],
		[ [ '-m' ],        'whois.ra.net'          ],
		[ [ '-P' ],        'whois.peeringdb.com'   ],
		[ [ '-r' ],        'whois.ripe.net'        ],
		[ [ '-c', 'xx' ],  'xx.whois-servers.net'  ],
		[ [ '-c', 'DE' ],  'DE.whois-servers.net'  ],
		[ [ '-h', 'whois.example.net' ], 'whois.example.net' ],
		# the last one wins
		[ [ '-r', '-a' ],  'whois.arin.net'        ],
		[ [ '-a', '-r' ],  'whois.ripe.net'        ],
		[ [ '-a', '-h', 'whois.example.net' ], 'whois.example.net' ],
		[ [ '-h', 'whois.example.net', '-a' ], 'whois.arin.net' ],
		);

	foreach my $row ( @table ) {
		my( $options, $host ) = @$row;
		my $label = "@$options";
		# not a comment, which ARIN and RIPE answers would lose
		my $r = run_whois( { $host => { response => "answer\n" } }, @$options, 'example' );
		is $r->{rc}, 0, "$label: returns 0";
		is $r->{connections}[0][0], $host, "$label: connects to $host";
		is scalar @{ $r->{connections} || [] }, 1, "$label: connects once";
		like $r->{connections}[0][1], qr/\A(?:43|whois|nicname)\z/, "$label: uses the whois port";
		is newlines( $r->{output} ), "answer\n", "$label: output";
		is $r->{error}, '', "$label: no error output";
		}
	};

subtest 'port' => sub {
	my $r = run_whois( { 'whois.example.net' => { response => "x\n" } },
		'-h', 'whois.example.net', '-p', '4321', 'example' );
	is $r->{connections}[0][1], '4321', '-p sets the port';

	$r = run_whois( { 'whois.example.net' => { response => "x\n" } },
		'-h', 'whois.example.net', '-p', 'rwhois', 'example' );
	is $r->{connections}[0][1], 'rwhois', '-p takes a service name';
	};

subtest 'default server' => sub {
	my %hosts = (
		'whois.iana.org'    => { response => "refer:        whois.example.net\nwhois:        whois.example.net\n" },
		'whois.example.net' => { response => "Domain Name: EXAMPLE.NET\n" },
		);

	my $r = run_whois( \%hosts, 'example.net' );
	is $r->{rc}, 0, 'returns 0';
	is_deeply [ map { $_->[0] } @{ $r->{connections} || [] } ],
		[ 'whois.iana.org', 'whois.example.net' ],
		'asks IANA, then follows its referral';
	is newlines( $r->{output} ),
		"refer:        whois.example.net\nwhois:        whois.example.net\n# whois.example.net\n\nDomain Name: EXAMPLE.NET\n",
		'output has both answers';
	is_deeply $r->{queries},
		[ 'whois.iana.org example.net\r\n', 'whois.example.net example.net\r\n' ],
		'both servers get the plain query';

	$r = run_whois( \%hosts, '-Q', 'example.net' );
	is_deeply [ map { $_->[0] } @{ $r->{connections} || [] } ], [ 'whois.iana.org' ],
		'-Q does not follow the referral';

	$r = run_whois( { 'ac.uk.whois-servers.net' => { response => "x\n" } }, 'example.ac.uk' );
	is_deeply [ map { $_->[0] } @{ $r->{connections} || [] } ], [ 'ac.uk.whois-servers.net' ],
		'an ac.uk name goes to ac.uk.whois-servers.net';

	{
	local $ENV{WHOIS_SERVER} = 'whois.example.net';
	local $ENV{RA_SERVER}    = 'whois.example.org';
	$r = run_whois( \%hosts, 'example.net' );
	is_deeply [ map { $_->[0] } @{ $r->{connections} || [] } ], [ 'whois.example.net' ],
		'WHOIS_SERVER comes before RA_SERVER and IANA';
	}

	{
	local $ENV{RA_SERVER} = 'whois.example.net';
	$r = run_whois( \%hosts, 'example.net' );
	is_deeply [ map { $_->[0] } @{ $r->{connections} || [] } ], [ 'whois.example.net' ],
		'RA_SERVER comes before IANA';
	}
	};

subtest 'queries' => sub {
	my @table = (
		# ARIN: "+" for full output, "+ a" for an AS number
		[ [ '-a' ], 'AS64496',     'whois.arin.net', '+ a 64496\r\n'        ],
		[ [ '-a' ], 'as64496',     'whois.arin.net', '+ a 64496\r\n'        ],
		[ [ '-a' ], 'AS',          'whois.arin.net', '+ a \r\n'             ],
		[ [ '-a' ], 'AS64496x',    'whois.arin.net', '+ AS64496x\r\n'       ],
		[ [ '-a' ], '192.0.2.1',   'whois.arin.net', '+ 192.0.2.1\r\n'      ],
		[ [ '-a' ], 'n 192.0.2.1', 'whois.arin.net', 'n 192.0.2.1\r\n'      ],
		[ [ '-a', '-S' ], 'AS64496', 'whois.arin.net', 'AS64496\r\n'        ],
		[ [ '-h', 'WHOIS.ARIN.NET' ], 'AS1', 'WHOIS.ARIN.NET', '+ a 1\r\n'  ],

		# DENIC: "-T dn,ace" for ASCII names, "-T dn" for others, even
		# with spaces
		[ [ '-h', 'whois.denic.de' ], 'example.de', 'whois.denic.de', '-T dn,ace example.de\r\n' ],
		[ [ '-c', 'de' ], 'example.de', 'de.whois-servers.net', '-T dn,ace example.de\r\n' ],
		[ [ '-h', 'whois.denic.de' ], "b\xc3\xbccher.de", 'whois.denic.de', '-T dn b\xc3\xbccher.de\r\n' ],
		[ [ '-h', 'whois.denic.de' ], 'a b', 'whois.denic.de', '-T dn,ace a b\r\n' ],
		[ [ '-S', '-h', 'whois.denic.de' ], 'example.de', 'whois.denic.de', 'example.de\r\n' ],

		# DK Hostmaster
		[ [ '-h', 'whois.dk-hostmaster.dk' ], 'example.dk', 'whois.dk-hostmaster.dk', '--show-handles example.dk\r\n' ],
		[ [ '-c', 'dk' ], 'example.dk', 'dk.whois-servers.net', '--show-handles example.dk\r\n' ],
		[ [ '-S', '-c', 'dk' ], 'example.dk', 'dk.whois-servers.net', 'example.dk\r\n' ],

		# Verisign, by its canonical name
		[ [ '-h', 'whois.verisign-grs.com' ], 'example.com', 'whois.verisign-grs.com', 'domain example.com\r\n' ],
		[ [ '-c', 'com' ], 'example.com', 'com.whois-servers.net', 'domain example.com\r\n' ],
		[ [ '-h', 'whois.verisign-grs.com' ], 'a b', 'whois.verisign-grs.com', 'a b\r\n' ],
		[ [ '-S', '-h', 'whois.verisign-grs.com' ], 'example.com', 'whois.verisign-grs.com', 'example.com\r\n' ],

		# everyone else gets the query as it is
		[ [ '-r' ], 'AS64496', 'whois.ripe.net', 'AS64496\r\n' ],
		[ [ '-A' ], 'AS64496', 'whois.apnic.net', 'AS64496\r\n' ],
		);

	foreach my $row ( @table ) {
		my( $options, $query, $host, $expected ) = @$row;
		my %hosts = ( $host => { response => "x\n" } );
		$hosts{$host}{canonical} = 'whois.verisign-grs.com' if $host eq 'com.whois-servers.net';
		my $r = run_whois( \%hosts, @$options, $query );
		is_deeply $r->{queries}, [ "$host $expected" ], "@$options <$query> sends <$expected>";
		}
	};

subtest 'ARIN and RIPE comments' => sub {
	my $response = <<'END';
#
# ARIN WHOIS data and services are subject to the Terms of Use
#

%
NetRange:       192.0.2.0 - 192.0.2.255
OrgName:        Example

# the rest is a footer
more
END

	my $trimmed = "NetRange:       192.0.2.0 - 192.0.2.255\nOrgName:        Example\n\n";

	foreach my $row ( [ '-a', 'whois.arin.net' ], [ '-r', 'whois.ripe.net' ] ) {
		my( $option, $host ) = @$row;
		my $r = run_whois( { $host => { response => $response } }, $option, '192.0.2.1' );
		is newlines( $r->{output} ), $trimmed,
			"$option: skips the leading comments and stops at the next one";

		$r = run_whois( { $host => { response => $response } }, '-S', $option, '192.0.2.1' );
		is newlines( $r->{output} ), $response, "$option -S: prints everything";
		}

	my $r = run_whois( { 'whois.apnic.net' => { response => $response } }, '-A', '192.0.2.1' );
	is newlines( $r->{output} ), $response, '-A: prints everything';
	};

subtest 'referrals between RIRs' => sub {
	# IANA refers to RIPE, which says the block isn't its own, so whois
	# guesses ARIN. ARIN refers back to RIPE, which whois already asked,
	# so it tries the first RIR it hasn't asked, APNIC. Each name starts
	# over. RIPE's "netname:" line only counts with a bare LF ending.
	my %hosts = (
		'whois.iana.org'  => { response => "whois:        whois.ripe.net\n" },
		'whois.ripe.net'  => { lf => 1, response =>
			"inetnum:        192.0.2.0 - 192.0.2.255\nnetname:        NON-RIPE-NCC-MANAGED-ADDRESS-BLOCK\n" },
		'whois.arin.net'  => { response => "NetRange:       192.0.2.0 - 192.0.2.255\nReferralServer:  whois://whois.ripe.net\n" },
		'whois.apnic.net' => { response => "inetnum:        192.0.2.0 - 192.0.2.255\n" },
		);

	my $one = join '',
		"whois:        whois.ripe.net\n",
		"# whois.ripe.net\n\n",
		"inetnum:        192.0.2.0 - 192.0.2.255\nnetname:        NON-RIPE-NCC-MANAGED-ADDRESS-BLOCK\n",
		"# whois.arin.net\n\n",
		"NetRange:       192.0.2.0 - 192.0.2.255\nReferralServer:  whois://whois.ripe.net\n",
		"# whois.apnic.net\n\n",
		"inetnum:        192.0.2.0 - 192.0.2.255\n";

	my $r = run_whois( \%hosts, '192.0.2.1', '192.0.2.2' );
	is $r->{rc}, 0, 'returns 0';
	is newlines( $r->{output} ), $one . $one, 'output for both names';

	my @chain = ( 'whois.iana.org', 'whois.ripe.net', 'whois.arin.net', 'whois.apnic.net' );
	is_deeply [ map { $_->[0] } @{ $r->{connections} || [] } ], [ @chain, @chain ],
		'servers, in order';

	is_deeply $r->{queries}, [
		map { my $n = $_; (
			"whois.iana.org $n\\r\\n",
			"whois.ripe.net $n\\r\\n",
			"whois.arin.net + $n\\r\\n",
			"whois.apnic.net $n\\r\\n",
			) } qw(192.0.2.1 192.0.2.2)
		], 'queries';

	%hosts = (
		'whois.ripe.net' => { response =>
			"inetnum:        192.0.2.0 - 192.0.2.255\r\nnetname:        NON-RIPE-NCC-MANAGED-ADDRESS-BLOCK\r\n" },
		);
	$r = run_whois( \%hosts, '-R', '-r', '192.0.2.1' );
	is_deeply [ map { $_->[0] } @{ $r->{connections} || [] } ], [ 'whois.ripe.net' ],
		'a "netname:" line with a CRLF ending does not send whois to ARIN';
	};
}

done_testing();
