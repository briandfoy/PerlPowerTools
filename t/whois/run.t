use strict;
use warnings;

use POSIX qw(ETIMEDOUT strerror);
use Test::More;

use lib qw(t/lib);
use Local::whois_server;

require './t/lib/common.pl';

my $program = 'bin/whois';

# bin/whois gives up on a server that sends nothing for this many
# seconds
my $timeout = 10;

subtest 'connection refused' => sub {
	my $server = Local::whois_server->start( refuse_connection => 1 );
	isa_ok $server, 'Local::whois_server';

	my $result = run_command( $program, [ '-h', '127.0.0.1', '-p', $server->port, 'example.com' ] );

	# like FreeBSD, whois reports a refused connection as a timeout
	is $result->{exit},   71, 'whois exits with EX_OSERR';
	is $result->{stderr}, 'whois: connect(): ' . strerror(ETIMEDOUT) . "\n", 'whois reports a timeout';

	$server->stop;
	};

subtest 'timeout' => sub {
	my $server = Local::whois_server->start( respond_delay => $timeout + 3 );
	isa_ok $server, 'Local::whois_server';

	my $pid = fork;
	die "Could not fork: $!\n" unless defined $pid;
	if( $pid == 0 ) {
		$server->accept;
		exit;
		}

	my $result = run_command( $program, [ '-h', '127.0.0.1', '-p', $server->port, 'example.com' ] );

	is $result->{exit},   71, 'whois exits with EX_OSERR';
	is $result->{stderr}, 'whois: read(): ' . strerror(ETIMEDOUT) . "\n", 'whois reports a timeout';

	kill 'KILL', $pid;
	waitpid $pid, 0;
	$server->stop;
	};

done_testing();
