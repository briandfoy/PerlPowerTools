use strict;
use warnings;

=head1 NAME

t/whois/lib/harness.pl - run whois against a fake whois server

=head1 SYNOPSIS

	require './t/whois/lib/harness.pl';

	my $server = start_server( responses => { 0 => $file } );
	my $port   = $server->{ports}[0];
	...
	my @queries = server_queries($server);
	stop_server($server);

	my $r = run_case( [ $^X, 'bin/whois' ], 't/data/whois/basic' );

=head1 DESCRIPTION

The whois tests must not use the network, so these routines start
F<t/whois/lib/fake_server.pl> in its own process. It listens on
ephemeral ports on 127.0.0.1 and logs the queries it gets. See that
file for the details.

=over 4

=cut

use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use IO::Socket::INET;
use IPC::Open3 qw(open3);
use IPC::Run3 qw(run3);
use Symbol qw(gensym);

my $Server_program = catfile( qw(t whois lib fake_server.pl) );

=item * start_server( responses => { INDEX => FILE, ... }, ports => N, set => { NAME => VALUE }, lf => [ INDEX, ... ] )

Start a fake server with N ports (default 2). It returns a hash
reference with C<pid>, C<ports> (an array reference), and C<log>.
The server replaces C<%NAME%> with VALUE in its responses. The ports
in C<lf> end their lines with a bare LF instead of CRLF.

=cut

sub start_server {
	my( %args ) = @_;
	my $count     = defined $args{ports} ? $args{ports} : 2;
	my $responses = $args{responses} || {};
	my $set       = $args{set} || {};
	my $lf        = $args{lf} || [];

	my $dir = tempdir( CLEANUP => 1 );
	my $log = catfile( $dir, 'queries.log' );

	my @command = (
		$^X, $Server_program, '--ports', $count, '--log', $log,
		map( { ( '--response', "$_=$responses->{$_}" ) } sort keys %$responses ),
		map( { ( '--set', "$_=$set->{$_}" ) } sort keys %$set ),
		map( { ( '--lf', $_ ) } @$lf ),
		);

	my $out = gensym;
	my $pid = open3( my $in, $out, undef, @command );
	close $in;

	my $line = <$out>;
	die "fake whois server did not start\n"
		unless defined $line and $line =~ m/\Aports: ([0-9 ]+)/;

	return { pid => $pid, ports => [ split ' ', $1 ], log => $log, out => $out };
	}

=item * server_queries( SERVER )

The log lines of the queries that the server got, without their
newlines, in the order it got them.

=cut

sub server_queries {
	my( $server ) = @_;
	return unless -e $server->{log};
	open my $fh, '<:raw', $server->{log} or die "Could not open <$server->{log}>: $!";
	chomp( my @lines = <$fh> );
	s/\r\z// for @lines;
	return @lines;
	}

=item * stop_server( SERVER )

=cut

sub stop_server {
	my( $server ) = @_;
	return unless $server->{pid};
	kill 'KILL', $server->{pid};
	waitpid $server->{pid}, 0;
	close $server->{out};
	delete $server->{pid};
	}

=item * closed_port()

A port on 127.0.0.1 that nothing listens on, as far as we can tell.
It was free a moment ago.

=cut

sub closed_port {
	my $socket = IO::Socket::INET->new(
		LocalAddr => '127.0.0.1',
		LocalPort => 0,
		Proto     => 'tcp',
		Listen    => 1,
		) or die "Could not listen: $@";
	my $port = $socket->sockport;
	close $socket;
	return $port;
	}

=item * placeholders( SERVER )

A hash of the placeholders that the case files may use, and their
values for this server: C<%PORT0%>, C<%PORT1%>, and so on,
C<%CLOSED_PORT%>, and C<%ETIMEDOUT%>, the local text for that error.
BSD whois reports ETIMEDOUT when it could not connect to any address
of a host, even when the connection was refused.

=cut

sub placeholders {
	my( $server ) = @_;
	my %values;
	foreach my $i ( 0 .. $#{ $server->{ports} } ) {
		$values{"%PORT$i%"} = $server->{ports}[$i];
		}
	$values{'%CLOSED_PORT%'} = $server->{closed_port} if defined $server->{closed_port};
	$values{'%ETIMEDOUT%'}   = do {
		require Errno;
		local $! = Errno::ETIMEDOUT();
		"$!";
		};
	return %values;
	}

=item * fill( TEXT, VALUES )

Replace the placeholders in TEXT.

=cut

sub fill {
	my( $text, $values ) = @_;
	return $text unless defined $text;
	$text =~ s/(%[A-Z0-9_]+%)/exists $values->{$1} ? $values->{$1} : $1/ge;
	return $text;
	}

=item * run_case( COMMAND, BASE )

Run the case at BASE (such as F<t/data/whois/basic>) with COMMAND (an
array reference, such as C<[ $^X, 'bin/whois' ]>) and return a hash
reference with C<stdout>, C<stderr>, C<exit>, C<signal>, C<queries> (the server
log as one string), and C<values> (the placeholders for this run).

The case files are BASE.args, the arguments, one per line;
BASE.env, KEY=VALUE environment settings, one per line; and
BASE.server0, BASE.server1, the responses for those fake servers.
Each may use the placeholders. WHOIS_SERVER and RA_SERVER are unset
unless BASE.env sets them.

=cut

sub run_case {
	my( $command, $base ) = @_;

	my %responses;
	foreach my $i ( 0, 1 ) {
		$responses{$i} = "$base.server$i" if -e "$base.server$i";
		}

	my $closed = closed_port();
	my $server = start_server(
		responses => \%responses,
		set       => { CLOSED_PORT => $closed },
		);
	$server->{closed_port} = $closed;
	my %values = placeholders($server);

	my @args = map { fill( $_, \%values ) } case_lines("$base.args");
	my %env  = map { split /=/, fill( $_, \%values ), 2 } case_lines("$base.env");

	local @ENV{ qw(WHOIS_SERVER RA_SERVER) };
	delete @ENV{ qw(WHOIS_SERVER RA_SERVER) };
	local @ENV{ keys %env } = values %env;

	run3( [ @$command, @args ], \'', \my $stdout, \my $stderr );
	my $exit   = $? >> 8;
	my $signal = $? & 127;

	stop_server($server);
	my @queries = server_queries($server);

	return {
		stdout  => defined $stdout ? $stdout : '',
		stderr  => defined $stderr ? $stderr : '',
		exit    => $exit,
		signal  => $signal,
		queries => join( '', map { "$_\n" } @queries ),
		values  => \%values,
		};
	}

=item * case_lines( FILE )

The lines of FILE without their line endings, or nothing if FILE does
not exist.

=cut

sub case_lines {
	my( $file ) = @_;
	return unless -e $file;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	chomp( my @lines = <$fh> );
	s/\r\z// for @lines;
	return @lines;
	}

=item * slurp( FILE )

=cut

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}

=item * is_modulino( PROGRAM )

True if PROGRAM looks like a modulino for C<PerlPowerTools::whois>:
it has that package and runs only when nothing loaded it. Loading a
program that isn't a modulino would run it, and it would exit.

=cut

sub is_modulino {
	my( $program ) = @_;
	my $source = slurp($program);
	return(
		$source =~ m/^\s*package\s+PerlPowerTools::whois\s*;/m
			and
		$source =~ m/\bunless\s+caller\b/
		);
	}

=item * load_whois( PROGRAM )

Load PROGRAM if it is a modulino. Return true if
C<PerlPowerTools::whois> then has a C<run> method.

=cut

sub load_whois {
	my( $program ) = @_;
	return 0 unless is_modulino($program);
	local @ARGV;
	my $ok = eval { require "./$program"; 1 };
	diag( "Could not load $program: $@" ) unless $ok;
	return( $ok and PerlPowerTools::whois->can('run') ) ? 1 : 0;
	}

=item * run_whois( HOSTS, ARGS )

Run C<< PerlPowerTools::whois->run(ARGS) >> in this process, through
the subclass C<PerlPowerTools::whois::Test>. That overrides
C<open_connection>, C<output_fh>, and C<error_fh>, so a named whois
server, such as F<whois.arin.net>, is a port on the fake server, and
the output goes to strings.

HOSTS is a hash of the hostnames that may be used, each with a hash
of C<response> (the text the server sends), C<lf> (true if its lines
end with a bare LF), and C<canonical> (the canonical name that
C<open_connection> reports, which is the hostname by default). A
connection to any other host fails without touching the network.

It returns a hash reference with C<rc> (what C<run> returned),
C<output>, C<error>, C<died> (what C<run> died with, if anything),
C<connections> (an array of the [ HOST, PORT ] that C<run> asked for),
and C<queries> (an array of "HOST QUERY" strings, with the query
escaped as in the server log). It returns an empty hash reference
if C<PerlPowerTools::whois> isn't loaded.

=cut

our( $Out_fh, $Err_fh, %Host_port, %Canonical, @Connections );

{
package PerlPowerTools::whois::Test;
our @ISA = ( 'PerlPowerTools::whois' );

sub output_fh { $main::Out_fh }
sub error_fh  { $main::Err_fh }

sub open_connection {
	my( $self, $host, $port ) = @_;
	push @main::Connections, [ $host, $port ];

	my $fake = $main::Host_port{ lc $host };
	die "test: no fake server for <$host>\n" unless defined $fake;

	my $socket = IO::Socket::INET->new(
		PeerAddr => '127.0.0.1',
		PeerPort => $fake,
		Proto    => 'tcp',
		) or die "test: could not connect to the fake server for <$host>: $@\n";
	binmode $socket;

	my $canonical = exists $main::Canonical{ lc $host } ? $main::Canonical{ lc $host } : $host;
	return ( $socket, $canonical );
	}
}

sub run_whois {
	my( $hosts, @args ) = @_;
	return {} unless PerlPowerTools::whois::Test->can('run');

	my @names = sort keys %$hosts;
	my $dir   = tempdir( CLEANUP => 1 );

	my( %responses, @lf );
	foreach my $i ( 0 .. $#names ) {
		my $host = $hosts->{ $names[$i] };
		my $file = catfile( $dir, "response$i" );
		open my $fh, '>:raw', $file or die "Could not open >$file: $!";
		print {$fh} defined $host->{response} ? $host->{response} : '';
		close $fh;
		$responses{$i} = $file;
		push @lf, $i if $host->{lf};
		}

	my $server = start_server(
		ports     => ( @names ? scalar @names : 1 ),
		responses => \%responses,
		lf        => \@lf,
		);

	local %Host_port = map { lc $names[$_] => $server->{ports}[$_] } 0 .. $#names;
	local %Canonical = map  { lc $_ => $hosts->{$_}{canonical} }
	                   grep { defined $hosts->{$_}{canonical} } @names;
	local @Connections;

	local( $Out_fh, $Err_fh );
	my( $output, $error ) = ( '', '' );
	open $Out_fh, '>', \$output or die "Could not open output string: $!";
	open $Err_fh, '>', \$error  or die "Could not open error string: $!";

	my $rc   = eval { PerlPowerTools::whois::Test->run(@args) };
	my $died = $@;
	close $Out_fh;
	close $Err_fh;

	stop_server($server);
	my @queries = map {
		my( $index, $query ) = split / /, $_, 2;
		"$names[$index] $query";
		} server_queries($server);

	return {
		rc          => $rc,
		output      => $output,
		error       => $error,
		died        => $died,
		connections => [ @Connections ],
		queries     => \@queries,
		};
	}

=item * newlines( TEXT )

TEXT with each run of carriage returns before a newline removed, since
whois servers send CRLF and Windows Perl adds another CR.

=cut

sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r+\n/\n/g;
	return $text;
	}

=back

=cut

1;
