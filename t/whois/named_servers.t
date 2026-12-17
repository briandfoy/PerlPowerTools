use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';

# Most of what whois does depends on the name of the server: the
# options -a, -A, -b, -c, -f, -g, -i, -I, -k, -l, -m, -P, and -r pick
# real servers, the query changes for ARIN, DENIC, DK Hostmaster, and
# Verisign, the comments around ARIN and RIPE answers go away, and
# referrals between the regional registries (RIRs) have their own
# rules. None of that can run through the command line without the
# network.
#
# The server, the port, whether whois follows referrals, the query it
# sends, and what it does with each line of an answer come from
# methods of an object that new makes from the command line, so these
# tests call the methods and never run whois. t/whois/files.t runs the
# whole program.
#
# Every expected result here comes from reading the reference, current
# FreeBSD usr.bin/whois/whois.c at commit 0b8224d1 (2023-11-27), not
# from running a whois, since these are real servers. The macOS whois
# (adv_cmds-235) has the same code for all of this.

my $program = 'bin/whois';
my $class   = 'PerlPowerTools::whois';

# whois reads these, so hide the real ones; a test that needs one sets it
local @ENV{ qw(WHOIS_SERVER RA_SERVER) };

sanity_test($program);

subtest 'load the modulino' => sub {
	require_ok "./$program";
	can_ok $class, qw(new server_for port recurse query_line find_referral
		is_actually_arin next_server trims_comments is_leading_comment is_comment);
	} or do {
	done_testing();
	note "No sense continuing without the $class methods\n";
	exit 255;
	};

subtest 'options that pick a server' => sub {
	# Each server and the option lists that pick it. When options
	# conflict, the last one wins.
	my %table = (
		'whois.arin.net'       => [ [ '-a' ], [ '-r', '-a' ], [ '-h', 'whois.example.net', '-a' ] ],
		'whois.apnic.net'      => [ [ '-A' ] ],
		'whois.abuse.net'      => [ [ '-b' ] ],
		'whois.afrinic.net'    => [ [ '-f' ] ],
		'whois.nic.gov'        => [ [ '-g' ] ],
		'whois.internic.net'   => [ [ '-i' ] ],
		'whois.iana.org'       => [ [ '-I' ] ],
		'whois.krnic.net'      => [ [ '-k' ] ],
		'whois.lacnic.net'     => [ [ '-l' ] ],
		'whois.ra.net'         => [ [ '-m' ] ],
		'whois.peeringdb.com'  => [ [ '-P' ] ],
		'whois.ripe.net'       => [ [ '-r' ], [ '-a', '-r' ] ],
		'xx.whois-servers.net' => [ [ '-c', 'xx' ] ],
		'DE.whois-servers.net' => [ [ '-c', 'DE' ] ],
		'whois.example.net'    => [ [ '-h', 'whois.example.net' ], [ '-a', '-h', 'whois.example.net' ] ],
		);

	foreach my $host ( sort keys %table ) {
		subtest $host => sub {
			foreach my $options ( @{ $table{$host} } ) {
				subtest "<@$options>" => sub {
					my $whois = $class->new( args => [ @$options, 'example' ] );
					isa_ok $whois, $class;
					can_ok $whois, 'server_for';
					is $whois->server_for('example'), $host, "@$options picks $host";
					};
				}
			};
		}
	};

subtest 'servers from the environment' => sub {
	subtest 'WHOIS_SERVER' => sub {
		local $ENV{WHOIS_SERVER} = 'whois.example.net';
		local $ENV{RA_SERVER}    = 'whois.example.org';
		my $whois = $class->new( args => [ 'example.net' ] );
		isa_ok $whois, $class;
		can_ok $whois, 'server_for';
		is $whois->server_for('example.net'), 'whois.example.net',
			'WHOIS_SERVER comes before RA_SERVER and the default';
		};

	subtest 'RA_SERVER' => sub {
		local $ENV{RA_SERVER} = 'whois.example.net';
		my $whois = $class->new( args => [ 'example.net' ] );
		isa_ok $whois, $class;
		can_ok $whois, 'server_for';
		is $whois->server_for('example.net'), 'whois.example.net',
			'RA_SERVER comes before the default';
		};

	subtest 'neither' => sub {
		my $whois = $class->new( args => [ 'example.ac.uk' ] );
		isa_ok $whois, $class;
		can_ok $whois, 'server_for';
		is $whois->server_for('example.ac.uk'), 'ac.uk.whois-servers.net',
			'without either, an ac.uk name gets its default';
		};
	};

subtest 'port' => sub {
	# Each port and the option list that sets it
	my %table = (
		'whois'  => [],
		'4321'   => [ '-p', '4321' ],
		'rwhois' => [ '-p', 'rwhois' ],
		);

	foreach my $port ( sort keys %table ) {
		subtest "port $port" => sub {
			my $whois = $class->new( args => [ @{ $table{$port} }, 'example' ] );
			isa_ok $whois, $class;
			can_ok $whois, 'port';
			is $whois->port, $port, "<@{ $table{$port} }> uses port $port";
			};
		}
	};

subtest 'following referrals' => sub {
	# Each option list and whether whois follows referrals with it
	my @table = (
		[ [],            1 ],
		[ [ '-Q' ],      0 ],
		[ [ '-a' ],      0 ],
		[ [ '-R', '-Q' ], 1 ],
		);

	subtest 'options' => sub {
		foreach my $row ( @table ) {
			my( $options, $expected ) = @$row;
			subtest "<@$options>" => sub {
				my $whois = $class->new( args => [ @$options, 'example' ] );
				isa_ok $whois, $class;
				can_ok $whois, 'recurse';
				is $whois->recurse, $expected, "<@$options> " . ( $expected ? 'follows' : 'does not follow' );
				};
			}
		};

	subtest 'environment' => sub {
		local $ENV{WHOIS_SERVER} = 'whois.example.net';
		my $whois = $class->new( args => [ 'example' ] );
		isa_ok $whois, $class;
		can_ok $whois, 'recurse';
		is $whois->recurse, 0, 'a server from the environment does not follow';
		};
	};

subtest 'IANA and its referral' => sub {
	my $whois = $class->new( args => [ 'example.net' ] );
	isa_ok $whois, $class;
	can_ok $whois, 'find_referral';
	is_deeply [ $whois->find_referral("refer:        whois.example.net\n") ], [],
		'a refer: line is not a referral';
	is_deeply [ $whois->find_referral("whois:        whois.example.net\n") ], [ 'whois.example.net', 'whois' ],
		'a whois: line refers to its server, on the default port';
	};

subtest 'queries' => sub {
	# Each server and its rows of options, query, and the query that
	# the server gets, without its CRLF.
	my %table = (
		# ARIN: "+" for full output, "+ a" for an AS number
		'whois.arin.net' => [
			[ [ '-a' ],       'AS64496',     '+ a 64496'   ],
			[ [ '-a' ],       'as64496',     '+ a 64496'   ],
			[ [ '-a' ],       'AS',          '+ a '        ],
			[ [ '-a' ],       'AS64496x',    '+ AS64496x'  ],
			[ [ '-a' ],       '192.0.2.1',   '+ 192.0.2.1' ],
			[ [ '-a' ],       'n 192.0.2.1', 'n 192.0.2.1' ],
			[ [ '-a', '-S' ], 'AS64496',     'AS64496'     ],
			],
		'WHOIS.ARIN.NET' => [
			[ [ '-h', 'WHOIS.ARIN.NET' ], 'AS1', '+ a 1' ],
			],

		# DENIC: "-T dn,ace" for ASCII names, "-T dn" for others, even
		# with spaces
		'whois.denic.de' => [
			[ [ '-h', 'whois.denic.de' ],       'example.de',       '-T dn,ace example.de'  ],
			[ [ '-h', 'whois.denic.de' ],       "b\xc3\xbccher.de", "-T dn b\xc3\xbccher.de" ],
			[ [ '-h', 'whois.denic.de' ],       'a b',              '-T dn,ace a b'         ],
			[ [ '-S', '-h', 'whois.denic.de' ], 'example.de',       'example.de'            ],
			],
		'de.whois-servers.net' => [
			[ [ '-c', 'de' ], 'example.de', '-T dn,ace example.de' ],
			],

		# DK Hostmaster
		'whois.dk-hostmaster.dk' => [
			[ [ '-h', 'whois.dk-hostmaster.dk' ], 'example.dk', '--show-handles example.dk' ],
			],
		'dk.whois-servers.net' => [
			[ [ '-c', 'dk' ],       'example.dk', '--show-handles example.dk' ],
			[ [ '-S', '-c', 'dk' ], 'example.dk', 'example.dk'                ],
			],

		# Verisign, by its canonical name
		'whois.verisign-grs.com' => [
			[ [ '-h', 'whois.verisign-grs.com' ],       'example.com', 'domain example.com' ],
			[ [ '-h', 'whois.verisign-grs.com' ],       'a b',         'a b'                ],
			[ [ '-S', '-h', 'whois.verisign-grs.com' ], 'example.com', 'example.com'        ],
			],
		'com.whois-servers.net' => [
			[ [ '-c', 'com' ], 'example.com', 'domain example.com' ],
			],

		# everyone else gets the query as it is
		'whois.ripe.net'  => [ [ [ '-r' ], 'AS64496', 'AS64496' ] ],
		'whois.apnic.net' => [ [ [ '-A' ], 'AS64496', 'AS64496' ] ],
		);

	# com.whois-servers.net is Verisign by its canonical name
	my %canonical = ( 'com.whois-servers.net' => 'whois.verisign-grs.com' );

	foreach my $host ( sort keys %table ) {
		subtest $host => sub {
			my $canonical = defined $canonical{$host} ? $canonical{$host} : $host;
			foreach my $row ( @{ $table{$host} } ) {
				my( $options, $query, $expected ) = @$row;
				subtest "<@$options> <$query>" => sub {
					my $whois = $class->new( args => [ @$options, $query ] );
					isa_ok $whois, $class;
					can_ok $whois, qw(query_line server_for);
					is $whois->query_line( $query, $whois->server_for($query), $canonical ), "$expected\r\n",
						"@$options <$query> sends <$expected>";
					};
				}
			};
		}
	};

subtest 'ARIN and RIPE comments' => sub {
	subtest 'which answers lose them' => sub {
		# Each option list, the server it picks, and whether its answer
		# loses its comments
		my @table = (
			[ [ '-a' ],       'whois.arin.net',  1 ],
			[ [ '-r' ],       'whois.ripe.net',  1 ],
			[ [ '-S', '-a' ], 'whois.arin.net',  0 ],
			[ [ '-S', '-r' ], 'whois.ripe.net',  0 ],
			[ [ '-A' ],       'whois.apnic.net', 0 ],
			);

		foreach my $row ( @table ) {
			my( $options, $host, $expected ) = @$row;
			subtest "<@$options>" => sub {
				my $whois = $class->new( args => [ @$options, '192.0.2.1' ] );
				isa_ok $whois, $class;
				can_ok $whois, 'trims_comments';
				is $whois->trims_comments($host), $expected,
					"$host " . ( $expected ? 'loses' : 'keeps' ) . ' its comments';
				};
			}
		};

	subtest 'leading comments' => sub {
		# Each line and whether it is skipped before the first other line
		my @table = (
			[ "#\n",                                                            1 ],
			[ "# ARIN WHOIS data and services are subject to the Terms of Use\n", 1 ],
			[ "%\n",                                                            1 ],
			[ "\n",                                                             1 ],
			[ "\r\n",                                                           1 ],
			[ "\0\n",                                                           1 ],
			[ "NetRange:       192.0.2.0 - 192.0.2.255\n",                       0 ],
			[ " # not at the start\n",                                         0 ],
			);

		my $whois = $class->new( args => [ '-a', '192.0.2.1' ] );
		isa_ok $whois, $class;
		can_ok $whois, 'is_leading_comment';

		subtest 'lines' => sub {
			foreach my $row ( @table ) {
				my( $line, $expected ) = @$row;
				( my $label = $line ) =~ s/([^\x20-\x7e])/sprintf '\\x%02x', ord $1/ge;
				is $whois->is_leading_comment($line), $expected,
					"<$label> " . ( $expected ? 'is' : 'is not' ) . ' a leading comment';
				}
			};
		};

	subtest 'the comment that ends the answer' => sub {
		# Each line and whether it ends a trimmed answer
		my @table = (
			[ "# the rest is a footer\n", 1 ],
			[ "#\n",                      1 ],
			[ "%\n",                      0 ],
			[ "\n",                       0 ],
			[ "more\n",                   0 ],
			);

		my $whois = $class->new( args => [ '-a', '192.0.2.1' ] );
		isa_ok $whois, $class;
		can_ok $whois, 'is_comment';

		subtest 'lines' => sub {
			foreach my $row ( @table ) {
				my( $line, $expected ) = @$row;
				( my $label = $line ) =~ s/\n\z//;
				is $whois->is_comment($line), $expected,
					"<$label> " . ( $expected ? 'ends' : 'does not end' ) . ' the answer';
				}
			};
		};
	};

subtest 'referrals between RIRs' => sub {
	# IANA refers to RIPE, which says the block isn't its own, so whois
	# guesses ARIN. ARIN refers back to RIPE, which whois already asked,
	# so it tries the first RIR it hasn't asked, APNIC. RIPE's
	# "netname:" line only counts with a bare LF ending.
	my $netname = 'netname:        NON-RIPE-NCC-MANAGED-ADDRESS-BLOCK';

	subtest 'RIPE says the block is not its own' => sub {
		my $whois = $class->new( args => [ '192.0.2.1' ] );
		isa_ok $whois, $class;
		can_ok $whois, 'is_actually_arin';
		is $whois->is_actually_arin("$netname\n"), 1, 'a bare LF netname line means ARIN';
		is $whois->is_actually_arin("$netname\r\n"), 0, 'a CRLF netname line does not';
		};

	subtest 'ARIN refers back to RIPE' => sub {
		my $whois = $class->new( args => [ '192.0.2.1' ] );
		isa_ok $whois, $class;
		can_ok $whois, 'find_referral';
		is_deeply [ $whois->find_referral("ReferralServer:  whois://whois.ripe.net\n") ],
			[ 'whois.ripe.net', 'whois' ], 'refers to RIPE';
		};

	subtest 'an RIR already asked' => sub {
		my $whois = $class->new( args => [ '192.0.2.1' ] );
		isa_ok $whois, $class;
		can_ok $whois, 'next_server';
		is_deeply [ $whois->next_server( 'whois.iana.org', 'whois.ripe.net', 'whois' ) ],
			[ 'whois.ripe.net', 'whois' ], 'IANA to RIPE';
		is_deeply [ $whois->next_server( 'whois.ripe.net', 'whois.arin.net', 'whois' ) ],
			[ 'whois.arin.net', 'whois' ], 'RIPE to ARIN';
		is_deeply [ $whois->next_server( 'whois.arin.net', 'whois.ripe.net', 'whois' ) ],
			[ 'whois.apnic.net', 'whois' ], 'ARIN back to RIPE goes to APNIC instead';
		};
	};

done_testing();
