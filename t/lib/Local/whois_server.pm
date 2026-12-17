package # hide from PAUSE
	Local::whois_server;
use strict;
use warnings;

use File::Spec;
use File::Temp qw(tempfile);

=head1 NAME

Local::whois_server - start and stop the fake whois server for tests

=head1 SYNOPSIS

	use lib qw(t/lib);
	use Local::whois_server;

	my $server = Local::whois_server->start(
		ports     => 2,
		responses => { 0 => $file0, 1 => $file1 },
		);

	my @ports = $server->ports;
	...
	$server->stop;

=head1 DESCRIPTION

This runs F<t/lib/whois_server.pl> in a child process and waits
until it says which ports it listens on.

=head2 Class methods

=over 4

=item * start( ARGS )

Start a server and return an object for it. The arguments are
key-value pairs, all optional:

=over 4

=item * ports - the number of ports to listen on (default 2)

=item * responses - a hash ref of port index to response file

=item * lf - an array ref of port indices that use bare LF endings

=item * idle - seconds without activity before the server exits

=item * log - the log file (default: a new temporary file)

=back

=back

=head2 Instance methods

=over 4

=item * closed_port

A port on 127.0.0.1 that nothing listens on.

=item * log

The path to the log file.

=item * pid

The process ID of the server.

=item * ports

The list of ports the server listens on.

=item * stop

Stop the server and wait for it to exit. The object does this
itself when it goes away.

=back

=cut

my $script = File::Spec->catfile( qw(t lib whois_server.pl) );

sub start {
	my( $class, %args ) = @_;

	my $log = $args{log};
	unless( defined $log ) {
		( undef, $log ) = tempfile( 'whois_log_XXXXXX', TMPDIR => 1, UNLINK => 1 );
		}

	my @command = ( $^X, $script, '--log', $log );
	push @command, '--ports', $args{ports} if defined $args{ports};
	push @command, '--idle',  $args{idle}  if defined $args{idle};
	push @command, map { ( '--lf', $_ ) } @{ $args{lf} || [] };
	my $responses = $args{responses} || {};
	push @command,
		map { ( '--response', "$_=$responses->{$_}" ) }
		sort keys %$responses;

	my $pid = open my $fh, '-|', @command
		or die "Could not start $script: $!\n";

	my $line = <$fh>;
	die "$script did not say which ports it uses\n"
		unless defined $line;
	my( $ports, $closed ) = $line =~ m/\Aports: ([\d ]+) closed: (\d+)/
		or die "Unexpected line from $script: $line";

	bless {
		closed_port => $closed,
		fh          => $fh,
		log         => $log,
		pid         => $pid,
		ports       => [ split ' ', $ports ],
		}, $class;
	}

sub closed_port { $_[0]{closed_port} }
sub log         { $_[0]{log} }
sub pid         { $_[0]{pid} }
sub ports       { @{ $_[0]{ports} } }

sub stop {
	my( $self ) = @_;
	return unless defined $self->{pid};
	kill 'TERM', $self->{pid};
	close $self->{fh};
	delete $self->{pid};
	return 1;
	}

sub DESTROY { $_[0]->stop }

1;
