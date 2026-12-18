use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';

# Every illegal way to call whois prints the usage message to standard
# error, prints nothing to standard output, and exits with EX_USAGE.
# None of these should get as far as connecting to a server.

my $program = 'bin/whois';
my $usage   = "usage: whois [-aAbfgiIklmPQrRS] [-c country-code | -h hostname] [-p port] name ...\n";

# If whois wrongly accepts a command line that doesn't pick a server,
# it should bother this machine instead of a real server
local $ENV{WHOIS_SERVER} = '127.0.0.1';

sanity_test($program);

subtest 'no names' => sub {
	my @table = (
		[],
		[ '--' ],
		[ '-a' ],
		[ '-QRS' ],
		[ '-a', '--' ],
		[ '-c', 'us' ],
		[ '-h', 'whois.example.net' ],
		[ '-p', '43' ],
		[ '-h', 'whois.example.net', '-p', '43' ],
		);

	gives_usage( $_ ) foreach @table;
	};

# Each command line and the option that has no argument
subtest 'missing option argument' => sub {
	my @table = (
		[ [ '-c' ],                            'c' ],
		[ [ '-h' ],                            'h' ],
		[ [ '-p' ],                            'p' ],
		[ [ '-ah' ],                           'h' ],
		[ [ '-Qp' ],                           'p' ],
		[ [ '-h', 'whois.example.net', '-p' ], 'p' ],
		);

	foreach my $row ( @table ) {
		my( $args, $option ) = @$row;
		gives_usage( $args, "whois: option requires an argument -- $option\n" );
		}
	};

subtest 'an option takes the next argument, whatever it is' => sub {
	my @table = (
		[ '-h', '--' ],
		[ '-h', '-a' ],
		[ '-h', '-z' ],
		[ '-hz' ],
		[ '-p', 'example.com' ],
		);

	gives_usage( $_ ) foreach @table;
	};

# Each command line and its first illegal option, which is the only
# one that whois complains about
subtest 'unknown options' => sub {
	my @table = (
		[ [ '-z' ],                      'z' ],
		[ [ '-z', 'example.com' ],       'z' ],
		[ [ '-4', 'example.com' ],       '4' ],
		[ [ '-a', '-z', 'example.com' ], 'z' ],

		# bundled with other options
		[ [ '-az', 'example.com' ],      'z' ],
		[ [ '-za', 'example.com' ],      'z' ],
		[ [ '-xz', 'example.com' ],      'x' ],
		[ [ '-zh' ],                     'z' ],
		[ [ '-z', '-h' ],                'z' ],

		# the wrong case
		[ [ '-q', 'example.com' ],       'q' ],
		[ [ '-C', 'us', 'example.com' ], 'C' ],

		# there are no long options
		[ [ '--host', 'example.com' ],   '-' ],
		[ [ '--a', 'example.com' ],      '-' ],
		[ [ '--help' ],                  '-' ],
		[ [ '--help', 'example.com' ],   '-' ],
		[ [ '--version' ],               '-' ],

		# these are after options with arguments
		[ [ '-p', '43', '-z', 'example.com' ],  'z' ],
		[ [ '-p43', '-z', 'example.com' ],      'z' ],
		[ [ '-Qh', '-a', '-z', 'example.com' ], 'z' ],

		# this is in BSD getopt's list of options, but it isn't one
		[ [ '-:', 'example.com' ],       ':' ],
		[ [ '-:z', 'example.com' ],      ':' ],
		);

	foreach my $row ( @table ) {
		my( $args, $option ) = @$row;
		gives_usage( $args, "whois: illegal option -- $option\n" );
		}
	};

# Getopt::Long puts the last - back with another - in front of it, and
# then that's the -- that ends the options
subtest 'a dash after other options' => sub {
	local our $TODO = 'Getopt::Long takes -Q- for -Q --';
	gives_usage( [ '-Q-', 'example.com' ], "whois: illegal option -- -\n" );
	};

subtest '-c with an option that picks a server' => sub {
	my @servers = (
		( map { [ "-$_" ] } qw(a A b f g i I k l m P r) ),
		[ '-h', 'whois.example.net' ],
		);

	foreach my $server ( @servers ) {
		gives_usage( [ '-c', 'us', @$server, 'example.com' ] );
		gives_usage( [ @$server, '-c', 'us', 'example.com' ] );
		}

	gives_usage( [ '-ac', 'us', 'example.com' ] );
	};

done_testing();

# Run whois with the arguments in the array reference ARGS. Standard
# error should be only the usage message, after BEFORE if there is one.
sub gives_usage {
	my( $args, $before ) = @_;
	$before = '' unless defined $before;

	subtest "<@$args>" => sub {
		my $result = run_command( $program, $args );
		is $result->{exit},   64, 'whois exits with EX_USAGE';
		is $result->{stdout}, '', 'there is no standard output';
		is $result->{stderr}, $before . $usage, 'standard error has the usage message';
		};
	}
