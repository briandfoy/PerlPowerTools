package # hide from PAUSE
	Local::whois_server;
use strict;
use warnings;

use IO::Socket::INET;

sub new {
	my( $class, %args ) = @_;
	my %defaults = (
		read_delay        => 0,
		refuse_connection => 0,
		respond_delay     => 0,
		);
	bless { %defaults, %args }, $class;
	}

sub start {
	my( $class, %args ) = @_;
	my $self = $class->new( %args );
	$self->{socket} = IO::Socket::INET->new(
		LocalAddr => '127.0.0.1',
		LocalPort => 0,
		Proto     => 'tcp',
		Listen    => 5,
		) or do {
			warn "Could not listen: $@\n";
			return;
			};
	$self->{port} = $self->{socket}->sockport;
	return $self->stop if $self->{refuse_connection};

	return $self;
	}

sub accept {
	my( $self ) = @_;
	while( $self->{socket} and my $client = $self->{socket}->accept ) {
		binmode $client;

		# stop listening before answering the last client, so the next
		# connection is refused
		$self->stop if defined $self->{clients} and --$self->{clients} == 0;

		print {$client} $self->{banner} if defined $self->{banner};
		sleep $self->{read_delay};
		my $query = <$client>;
		sleep $self->{respond_delay};
		my $response = $self->response_to( $query );
		print {$client} $response if defined $response;
		}
	}

# Answer connections in another process until stop, on a new port. That
# process runs this file, which prints its port. This isn't a fork
# because on Windows that's a thread in this process, and the port
# would stay open after stop.
sub serve {
	my( $self ) = @_;
	$self->stop;

	# hex gets through any command line as it is
	my @options = map { "$_=" . unpack 'H*', $self->{$_} }
		grep { defined $self->{$_} } sort keys %$self;

	$self->{pid} = open( $self->{output}, '-|', $^X, __FILE__, @options )
		or die "Could not start the test server: $!\n";
	my $port = readline $self->{output};
	die "The test server did not start\n" unless defined $port;
	chomp $port;
	$self->{port} = $port;

	return $self;
	}

# The answer that the real server named in the host option gave to
# this query, or the response option if there isn't one. Each line of
# captures.txt is a host, the file with its answer, and the query.
sub response_to {
	my( $self, $query ) = @_;
	return $self->{response} unless defined $self->{host} and defined $query;
	$query =~ s/\r\n\z//;

	my $dir = 't/data/whois';
	open my $captures, '<', "$dir/captures.txt" or do {
		warn "Could not open $dir/captures.txt: $!\n";
		return;
		};
	while( my $line = <$captures> ) {
		chomp $line;
		my( $host, $file, $captured ) = split ' ', $line, 3;
		next unless $host eq $self->{host} and $captured eq $query;

		open my $fh, '<:raw', "$dir/$file" or do {
			warn "Could not open $dir/$file: $!\n";
			return;
			};
		local $/;
		return scalar <$fh>;
		}

	return $self->{response};
	}

sub port {
	my( $self ) = @_;
	return $self->{port};
	}

sub stop {
	my( $self ) = @_;
	my $socket = delete $self->{socket};
	close $socket if $socket;

	if( my $pid = delete $self->{pid} ) {
		# closing the pipe waits for the process and sets $?, which is
		# the exit status when this runs from DESTROY at the end of a test
		local $?;
		kill 'KILL', $pid;
		close( delete $self->{output} );
		}

	return $self;
	}

sub DESTROY {
	my( $self ) = @_;
	$self->stop;
	}

# The process that serve starts
unless( caller ) {
	my %args = map { my( $name, $hex ) = split /=/, $_, 2; $name => pack 'H*', $hex } @ARGV;
	my $server = __PACKAGE__->start( %args ) or exit 1;
	$| = 1;
	print $server->port, "\n";
	$server->accept;
	}

1;
