use strict;
use warnings;

use Errno qw(ECONNREFUSED);
use IO::Socket::INET;
use POSIX qw(WNOHANG);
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

	my $open  = is_open( $server->port );
	my $error = $! + 0;
	ok ! $open, 'the connection fails';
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
	my $server = serve( response => $response );

	my $client = connect_to( $server->port );
	if( ok defined $client, 'the client connects' ) {
		print {$client} "example.com\r\n";
		my $got = do { local $/; <$client> };
		is $got, $response, 'the client gets the response';
		}

	$server->stop;
	};

subtest 'banner' => sub {
	my $banner = "Welcome to the test whois server\r\n";
	my $server = serve( banner => $banner );

	my $client = connect_to( $server->port );
	if( ok defined $client, 'the client connects' ) {
		read $client, my $got, length $banner;
		is $got, $banner, 'the client gets the banner before it sends a query';
		}

	$server->stop;
	};

subtest 'stop' => sub {
	my $server = serve();
	my $pid    = $server->{pid};

	# the server is waiting for this client's query when it stops
	my $client = connect_to( $server->port );
	ok defined $client, 'the client connects';

	$server->stop;
	is_stopped( $pid, $server->port );
	};

subtest 'a test that dies' => sub {
	my( $pid, $port );
	eval {
		my $server = serve();
		( $pid, $port ) = ( $server->{pid}, $server->port );
		ok is_open( $port ), 'the port is open';
		die "The test died\n";
		};
	is $@, "The test died\n", 'the error is still there after the server stops';

	is_stopped( $pid, $port );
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

# True if something takes a connection on this port. This doesn't use a
# Timeout, since IO::Socket then connects differently, and on macOS 26
# a refused connection looks like a good one.
sub is_open {
	my( $port ) = @_;
	return defined IO::Socket::INET->new(
		PeerAddr => '127.0.0.1',
		PeerPort => $port,
		Proto    => 'tcp',
		);
	}

# Check that a server's process is gone and its port is closed
sub is_stopped {
	my( $pid, $port ) = @_;

	SKIP: {
		skip 'waitpid can return the same process twice on Windows', 1 if $^O eq 'MSWin32';
		is waitpid( $pid, WNOHANG ), -1, 'the process is gone';
		}
	ok ! is_open( $port ), 'the port is closed';
	}

# Start a server with these options in another process, send it a
# query, and wait for a response. Return true if nothing came back
# before the timeout.
sub times_out {
	my( %args ) = @_;
	my $server = serve( %args );

	my $timed_out;
	my $client = connect_to( $server->port );
	if( ok defined $client, 'the client connects' ) {
		print {$client} "example.com\r\n";
		my $rin = '';
		vec( $rin, fileno $client, 1 ) = 1;
		$timed_out = select( $rin, undef, undef, $timeout ) == 0;
		}

	$server->stop;
	return $timed_out;
	}

# Start a server with these options that answers in another process
sub serve {
	my( %args ) = @_;

	my $server = Local::whois_server->start( %args );
	isa_ok $server, 'Local::whois_server';

	return $server->serve;
	}
