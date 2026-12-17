use strict;
use warnings;

use Errno qw(ECONNREFUSED);
use IO::Socket::INET;
use Test::More;

use lib qw(t/lib);
use Local::whois_server;

# The client gives up on connecting, or on waiting for a response,
# after this many seconds. A server delay longer than this looks like
# a timeout to the client.
my $timeout = 7;

subtest 'refuse_connection' => sub {
	my $server = Local::whois_server->start( refuse_connection => 1 );
	isa_ok $server, 'Local::whois_server';

	my $client = connect_to( $server->port );
	my $error  = $! + 0;
	ok ! defined $client, 'the connection fails';
	is $error, ECONNREFUSED, 'the connection is refused';
	};

subtest 'read_delay' => sub {
	ok times_out( read_delay => $timeout + 3 ), 'the client times out';
	};

subtest 'respond_delay' => sub {
	ok times_out( respond_delay => $timeout + 3 ), 'the client times out';
	};

subtest 'response' => sub {
	my $response = "Domain Name: EXAMPLE.COM\r\n";
	my( $server, $pid ) = serve( response => $response );

	my $client = connect_to( $server->port );
	if( ok defined $client, 'the client connects' ) {
		print {$client} "example.com\r\n";
		my $got = do { local $/; <$client> };
		is $got, $response, 'the client gets the response';
		}

	stop_serving( $pid );
	};

subtest 'banner' => sub {
	my $banner = "Welcome to the test whois server\r\n";
	my( $server, $pid ) = serve( banner => $banner );

	my $client = connect_to( $server->port );
	if( ok defined $client, 'the client connects' ) {
		read $client, my $got, length $banner;
		is $got, $banner, 'the client gets the banner before it sends a query';
		}

	stop_serving( $pid );
	};

done_testing();

sub connect_to {
	my( $port ) = @_;
	IO::Socket::INET->new(
		PeerAddr => '127.0.0.1',
		PeerPort => $port,
		Proto    => 'tcp',
		Timeout  => $timeout,
		);
	}

# Start a server with these options in a child process, send it a
# query, and wait for a response. Return true if nothing came back
# before the timeout.
sub times_out {
	my( %args ) = @_;
	my( $server, $pid ) = serve( %args );

	my $timed_out;
	my $client = connect_to( $server->port );
	if( ok defined $client, 'the client connects' ) {
		print {$client} "example.com\r\n";
		my $rin = '';
		vec( $rin, fileno $client, 1 ) = 1;
		$timed_out = select( $rin, undef, undef, $timeout ) == 0;
		}

	stop_serving( $pid );
	return $timed_out;
	}

# Start a server with these options and run its accept loop in a
# child process. Return the server and the child's process ID.
sub serve {
	my( %args ) = @_;

	my $server = Local::whois_server->start( %args );
	isa_ok $server, 'Local::whois_server';

	my $pid = fork;
	die "Could not fork: $!\n" unless defined $pid;
	if( $pid == 0 ) {
		$server->accept;
		exit;
		}

	return( $server, $pid );
	}

sub stop_serving {
	my( $pid ) = @_;
	kill 'KILL', $pid;
	waitpid $pid, 0;
	}
