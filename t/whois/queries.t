use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';

# Make an object from each command line and check the text of the
# queries it would send, one for each name. Nothing here connects to a
# server. A bad command line makes an object that has no queries.
#
# The expected queries come from whois() in FreeBSD's
# usr.bin/whois/whois.c at commit 0b8224d1 (2023-11-27).

my $program = 'bin/whois';
my $class   = 'PerlPowerTools::whois';

# whois reads these, so hide the real ones
local @ENV{ qw(WHOIS_SERVER RA_SERVER) };

# whois gets a server's canonical name when it connects. It only
# matters for this one, which is another name for Verisign's server.
my %canonical = ( 'com.whois-servers.net' => 'whois.verisign-grs.com' );

sanity_test($program);

subtest 'load the modulino' => sub {
	require_ok "./$program";
	can_ok $class, qw(new names server_for query_line);
	} or do {
	done_testing();
	note "No sense continuing without the $class methods\n";
	exit 255;
	};

# In the tables of good command lines, each row is the command line and
# the query for each of its names, without the CRLF.

subtest 'no options' => sub {
	my @table = (
		[ [ 'example.com' ],         'example.com'       ],
		[ [ 'EXAMPLE.com' ],         'EXAMPLE.com'       ],
		[ [ 'AS64496' ],             'AS64496'           ],
		[ [ '192.0.2.1' ],           '192.0.2.1'         ],
		[ [ '2001:db8::1' ],         '2001:db8::1'       ],
		[ [ 'two words' ],           'two words'         ],
		[ [ 'example.ac.uk' ],       'example.ac.uk'     ],
		[ [ 'EXAMPLE-RIPE' ],        'EXAMPLE-RIPE'      ],

		# these go to ARIN, which gets a + for full output
		[ [ 'EXAMPLE-ARIN' ],        '+ EXAMPLE-ARIN'    ],
		[ [ 'n EXAMPLE-ARIN' ],      'n EXAMPLE-ARIN'    ],

		# everything after -- or the first name is a name
		[ [ '--', 'example.com' ],   'example.com'       ],
		[ [ '--', '-a' ],            '-a'                ],
		[ [ 'example.com', '-a' ],   'example.com', '-a' ],
		);

	sends(@$_) foreach @table;
	};

subtest 'options that pick a server' => sub {
	# most servers get the name as it is
	foreach my $letter ( qw(A b f g i I k l m P r) ) {
		sends( [ "-$letter", $_ ], $_ ) foreach qw(example.com AS64496 192.0.2.1);
		}
	};

subtest 'ARIN' => sub {
	my @table = (
		[ [ '-a', 'example.com' ],   '+ example.com' ],
		[ [ '-a', '192.0.2.1' ],     '+ 192.0.2.1'   ],
		[ [ '-a', '' ],              '+ '            ],

		# AS and only digits is an AS number
		[ [ '-a', 'AS64496' ],       '+ a 64496'     ],
		[ [ '-a', 'as64496' ],       '+ a 64496'     ],
		[ [ '-a', 'AS' ],            '+ a '          ],
		[ [ '-a', 'AS64496x' ],      '+ AS64496x'    ],
		[ [ '-a', '64496' ],         '+ 64496'       ],

		# a space means that the query already has its own flags
		[ [ '-a', 'n 192.0.2.1' ],   'n 192.0.2.1'   ],
		[ [ '-a', 'AS 64496' ],      'AS 64496'      ],
		);

	sends(@$_) foreach @table;
	};

subtest '-c' => sub {
	my @table = (
		[ [ '-c', 'us', 'example.us' ],         'example.us'                ],
		[ [ '-cus', 'example.us' ],             'example.us'                ],

		# DENIC wants to know if the name is only ASCII, and a space
		# doesn't matter
		[ [ '-c', 'de', 'example.de' ],         '-T dn,ace example.de'      ],
		[ [ '-c', 'DE', 'example.de' ],         '-T dn,ace example.de'      ],
		[ [ '-cde', 'example.de' ],             '-T dn,ace example.de'      ],
		[ [ '-c', 'de', "b\xc3\xbccher.de" ],   "-T dn b\xc3\xbccher.de"    ],
		[ [ '-c', 'de', 'two words' ],          '-T dn,ace two words'       ],

		# DK Hostmaster
		[ [ '-c', 'dk', 'example.dk' ],         '--show-handles example.dk' ],
		[ [ '-c', 'dk', 'two words' ],          '--show-handles two words'  ],

		# Verisign
		[ [ '-c', 'com', 'example.com' ],       'domain example.com'        ],
		[ [ '-c', 'com', 'two words' ],         'two words'                 ],

		# the server changes the query, not the name
		[ [ '-c', 'us', 'example.de' ],         'example.de'                ],
		[ [ '-c', 'de', 'example.com' ],        '-T dn,ace example.com'     ],
		);

	sends(@$_) foreach @table;
	};

subtest '-S sends the name as it is' => sub {
	my @table = (
		[ [ '-S', 'example.com' ],                  'example.com'       ],
		[ [ '-S', 'EXAMPLE-ARIN' ],                 'EXAMPLE-ARIN'      ],
		[ [ '-S', '-a', 'AS64496' ],                'AS64496'           ],
		[ [ '-a', '-S', 'AS64496' ],                'AS64496'           ],
		[ [ '-aS', '192.0.2.1' ],                   '192.0.2.1'         ],
		[ [ '-S', '-c', 'de', 'example.de' ],       'example.de'        ],
		[ [ '-Scde', "b\xc3\xbccher.de" ],          "b\xc3\xbccher.de"  ],
		[ [ '-c', 'dk', '-S', 'example.dk' ],       'example.dk'        ],
		[ [ '-c', 'com', '-S', 'example.com' ],     'example.com'       ],
		);

	sends(@$_) foreach @table;
	};

subtest '-Q and -R do not change the query' => sub {
	foreach my $option ( qw(-Q -R -QR) ) {
		my @table = (
			[ [ $option, 'example.com' ],             'example.com'               ],
			[ [ $option, '-r', 'AS64496' ],           'AS64496'                   ],
			[ [ $option, '-a', 'AS64496' ],           '+ a 64496'                 ],
			[ [ $option, '-c', 'de', 'example.de' ],  '-T dn,ace example.de'      ],
			[ [ $option, '-c', 'dk', 'example.dk' ],  '--show-handles example.dk' ],
			[ [ $option, '-c', 'com', 'example.com' ], 'domain example.com'       ],
			[ [ $option, '-S', '-a', 'AS64496' ],     'AS64496'                   ],
			);

		sends(@$_) foreach @table;
		}
	};

subtest 'the last option that picks a server wins' => sub {
	my @table = (
		[ [ '-r', '-a', 'AS64496' ],             '+ a 64496'            ],
		[ [ '-a', '-r', 'AS64496' ],             'AS64496'              ],
		[ [ '-ra', 'AS64496' ],                  '+ a 64496'            ],
		[ [ '-ar', 'AS64496' ],                  'AS64496'              ],
		[ [ '-c', 'us', '-c', 'de', 'example' ], '-T dn,ace example'    ],
		[ [ '-c', 'de', '-c', 'us', 'example' ], 'example'              ],
		);

	sends(@$_) foreach @table;
	};

subtest 'several names' => sub {
	my @table = (
		[ [ 'example.com', 'example.net' ],          'example.com', 'example.net'                ],
		[ [ 'example.com', 'EXAMPLE-ARIN' ],         'example.com', '+ EXAMPLE-ARIN'             ],
		[ [ '-a', 'AS64496', '192.0.2.1', 'n x' ],   '+ a 64496', '+ 192.0.2.1', 'n x'           ],
		[ [ '-c', 'de', 'a.de', "\xc3\xbc.de" ],     '-T dn,ace a.de', "-T dn \xc3\xbc.de"       ],
		[ [ '-S', '-a', 'AS64496', '192.0.2.1' ],    'AS64496', '192.0.2.1'                      ],
		);

	sends(@$_) foreach @table;
	};

# The rest of these have no queries

subtest 'no names' => sub {
	my @table = (
		[],
		[ '--' ],
		[ '-a' ],
		[ '-a', '--' ],
		[ '-QRS' ],
		[ '-c', 'us' ],
		);

	sends($_) foreach @table;
	};

# The empty name has no default server, but any other server gets it
subtest 'the empty name' => sub {
	sends( [ '' ] );
	};

subtest '-c without its argument' => sub {
	my @table = (
		[ '-c' ],
		[ '-Qc' ],

		# -c takes the next argument, whatever it is
		[ '-c', 'example.com' ],
		[ '-c', '-a' ],
		);

	sends($_) foreach @table;
	};

subtest 'unknown options' => sub {
	# Getopt::Std warns about each of these, except for -:
	local $SIG{__WARN__} = sub { warn @_ unless $_[0] =~ m/\AUnknown option: / };

	my @table = (
		[ '-z', 'example.com' ],
		[ '-az', 'example.com' ],
		[ '-za', 'example.com' ],
		[ '-a', '-z', 'example.com' ],
		[ '-q', 'example.com' ],
		[ '-C', 'us', 'example.com' ],
		[ '-4', 'example.com' ],
		[ '-:', 'example.com' ],
		);

	sends($_) foreach @table;
	};

subtest '-c with an option that picks a server' => sub {
	foreach my $letter ( qw(a A b f g i I k l m P r) ) {
		sends( [ '-c', 'us', "-$letter", 'example.com' ] );
		sends( [ "-$letter", '-c', 'us', 'example.com' ] );
		sends( [ "-${letter}cus", 'example.com' ] );
		}
	};

done_testing();

# Make an object from the command line in the array reference ARGS, and
# check that its queries are the rest of the arguments.
sub sends {
	my( $args, @expected ) = @_;

	subtest label(@$args) => sub {
		my $whois = $class->new( args => $args );
		isa_ok $whois, $class;

		my $description = @expected ? 'sends ' . label(@expected) : 'sends nothing';
		is_deeply [ queries($whois) ], [ map { "$_\r\n" } @expected ], $description;
		};
	}

# The text that WHOIS would send for each of its names, in order. It
# stops at a name that has no server, as whois does.
sub queries {
	my( $whois ) = @_;

	my @queries;
	foreach my $name ( $whois->names ) {
		my $host = $whois->server_for($name);
		last unless defined $host;
		my $canonical = defined $canonical{$host} ? $canonical{$host} : $host;
		push @queries, $whois->query_line( $name, $host, $canonical );
		}

	return @queries;
	}

# Show each string in <>, with anything that isn't printable ASCII in hex
sub label {
	my( @strings ) = @_;
	s/([^\x20-\x7e])/sprintf '\\x%02x', ord $1/ge foreach @strings;
	return @strings ? join( ' ', map { "<$_>" } @strings ) : '<>';
	}
