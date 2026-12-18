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
	return $self;
	}

sub DESTROY {
	my( $self ) = @_;
	$self->stop;
	}

1;
