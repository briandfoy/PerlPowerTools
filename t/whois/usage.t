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

# Getopt::Std says nothing about a missing argument
subtest 'missing option argument' => sub {
	my @table = (
		[ '-c' ],
		[ '-h' ],
		[ '-p' ],
		[ '-ah' ],
		[ '-Qp' ],
		[ '-h', 'whois.example.net', '-p' ],

		# the option takes the next argument, whatever it is, and
		# that leaves no names
		[ '-h', '--' ],
		[ '-h', '-a' ],
		[ '-p', 'example.com' ],
		);

	gives_usage( $_ ) foreach @table;
	};

# Each command line and the options that Getopt::Std complains about
subtest 'unknown options' => sub {
	my @table = (
		[ [ '-z' ],                      'z' ],
		[ [ '-z', 'example.com' ],       'z' ],
		[ [ '-4', 'example.com' ],       '4' ],
		[ [ '-a', '-z', 'example.com' ], 'z' ],

		# bundled with other options
		[ [ '-az', 'example.com' ],      'z' ],
		[ [ '-za', 'example.com' ],      'z' ],
		[ [ '-xz', 'example.com' ],      'x', 'z' ],

		# the wrong case
		[ [ '-q', 'example.com' ],       'q' ],
		[ [ '-C', 'us', 'example.com' ], 'C' ],

		# there are no long options, so this is -- and then -h ost
		[ [ '--host', 'example.com' ],   '-' ],

		# Getopt::Std accepts this one, since : is in its spec
		[ [ '-:', 'example.com' ] ],
		);

	foreach my $row ( @table ) {
		my( $args, @unknown ) = @$row;
		gives_usage( $args, join '', map { "Unknown option: $_\n" } @unknown );
		}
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

# Getopt::Std prints its own message for these, which depends on its
# version and perl's, then goes on, and there are no names
subtest 'long options that Getopt::Std handles' => sub {
	foreach my $option ( qw(--help --version) ) {
		subtest "<$option>" => sub {
			my $result = run_command( $program, [ $option ] );
			is $result->{exit},   64, 'whois exits with EX_USAGE';
			is $result->{stdout}, '', 'there is no standard output';
			like $result->{stderr}, qr/^\Q$usage\E\z/m, 'standard error ends with the usage message';
			};
		}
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
