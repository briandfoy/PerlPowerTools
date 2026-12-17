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
	while( my $client = $self->{socket}->accept ) {
		print {$client} $self->{banner} if defined $self->{banner};
		sleep $self->{read_delay};
		my $query = <$client>;
		sleep $self->{respond_delay};
		print {$client} $self->{response} if defined $self->{response};
		}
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
