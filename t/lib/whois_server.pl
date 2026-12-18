#!/usr/bin/perl
use strict;
use warnings;

=head1 NAME

t/lib/whois_server.pl - a fake whois server for the whois tests

=head1 SYNOPSIS

	perl t/lib/whois_server.pl --ports 2 --log LOGFILE \
		--response 0=FILE0 --response 1=FILE1

=head1 DESCRIPTION

This listens on several ephemeral ports on 127.0.0.1, so a test can
pretend there are several whois servers. It prints one line to
standard output when it is ready, C<ports: PORT0 PORT1 ... closed:
CLOSED>, and then nothing else. CLOSED is a port on 127.0.0.1 that
nothing listens on, as far as it can tell: it was free a moment ago.

For each connection, it reads the query up to the first newline,
appends a line to the log file, sends the response for that port, and
closes the connection. A log line is the index of the port, a space,
and the query bytes with C<\r>, C<\n>, C<\\>, and other non-printable
bytes escaped, such as:

	0 example.com\r\n

The response for port N comes from the file given with C<--response
N=FILE>. In a response, C<%PORTn%> becomes the number of port n,
C<%CLOSED_PORT%> becomes CLOSED, and C<%QUERY%> becomes the query
without its line ending. Every line of the response goes out with a
CRLF ending, as most whois servers send them, unless C<--lf N> says
that port N uses bare LF endings, as some RIR servers do. A port
without a response file sends nothing.

It exits when nothing has happened for C<--idle> seconds (default
60), so a test that forgets to stop it does not leave it around.

=cut

use Getopt::Long qw(GetOptions);
use IO::Select;
use IO::Socket::INET;

my( %responses, @lf );
my $count = 2;
my $idle  = 60;
my $log;

GetOptions(
	'ports=i'    => \$count,
	'lf=i'       => \@lf,
	'idle=i'     => \$idle,
	'log=s'      => \$log,
	'response=s' => sub {
		my( $index, $file ) = split /=/, $_[1], 2;
		$responses{$index} = $file;
		},
	) or die "bad arguments\n";
die "no --log\n" unless defined $log;

my( @listeners, %index_of );
foreach my $index ( 0 .. $count - 1 ) {
	my $socket = IO::Socket::INET->new(
		LocalAddr => '127.0.0.1',
		LocalPort => 0,
		Proto     => 'tcp',
		Listen    => 5,
		ReuseAddr => 1,
		) or die "Could not listen: $@\n";
	push @listeners, $socket;
	$index_of{ fileno $socket } = $index;
	}

my @ports = map { $_->sockport } @listeners;

# A port that was free a moment ago
my $closed = do {
	my $socket = IO::Socket::INET->new(
		LocalAddr => '127.0.0.1',
		LocalPort => 0,
		Proto     => 'tcp',
		Listen    => 1,
		) or die "Could not listen: $@\n";
	my $port = $socket->sockport;
	close $socket;
	$port;
	};

my %lf = map { $_ => 1 } @lf;
my %text;
foreach my $index ( keys %responses ) {
	open my $fh, '<:raw', $responses{$index}
		or die "Could not open <$responses{$index}>: $!\n";
	local $/;
	my $text = <$fh>;
	$text = '' unless defined $text;
	$text =~ s/%PORT(\d+)%/defined $ports[$1] ? $ports[$1] : "%PORT$1%"/ge;
	$text =~ s/%CLOSED_PORT%/$closed/g;
	$text =~ s/\r?\n/ $lf{$index} ? "\n" : "\r\n" /ge;
	$text{$index} = $text;
	}

$| = 1;
print "ports: @ports closed: $closed\n";

my $select = IO::Select->new(@listeners);
while( my @ready = $select->can_read($idle) ) {
	foreach my $listener ( @ready ) {
		my $client = $listener->accept or next;
		binmode $client;
		my $index = $index_of{ fileno $listener };

		my $query = read_query($client);
		log_query( $index, $query );

		my $response = defined $text{$index} ? $text{$index} : '';
		( my $bare = $query ) =~ s/\r?\n\z//;
		$response =~ s/%QUERY%/$bare/g;
		print {$client} $response;
		close $client;
		}
	}

exit 0;

# Read up to and including the first newline, or until the client
# stops sending or has sent nothing new for a while.
sub read_query {
	my( $client ) = @_;
	my $query = '';
	my $select = IO::Select->new($client);
	while( $select->can_read(10) ) {
		my $n = sysread $client, my $buffer, 1024;
		last unless $n;
		$query .= $buffer;
		last if $query =~ m/\n/;
		}
	return $query;
	}

sub log_query {
	my( $index, $query ) = @_;
	$query =~ s/\\/\\\\/g;
	$query =~ s/\r/\\r/g;
	$query =~ s/\n/\\n/g;
	$query =~ s/([^\x20-\x7e])/sprintf '\\x%02x', ord $1/ge;
	open my $fh, '>>:raw', $log or die "Could not open >>$log: $!\n";
	print {$fh} "$index $query\n";
	close $fh;
	}
