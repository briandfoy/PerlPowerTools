use strict;
use warnings;

use Test::More;

use lib qw(t/lib);
use Local::whois_server;

require './t/lib/common.pl';

# Each line of captures.txt has a real whois server, the file with an
# answer it gave, and the query it answered. This runs bin/whois with
# each query, against its own test server that plays the real one.

my $program  = 'bin/whois';
my $captures = 't/data/whois/captures.txt';

# These answers have the range that the address is in, but not the
# address itself
my %ranges = (
	'rwhois.he.net 216.218.186.2'      => '216.218.186.0/24',
	'whois.afrinic.net 196.216.2.21'   => '196.216.2.0 - 196.216.3.255',
	'whois.afrinic.net 8.8.8.8'        => '0.0.0.0 - 255.255.255.255',
	'whois.apnic.net 207.148.30.186'   => '207.0.0.0 - 207.255.255.255',
	'whois.iana.org 8.8.8.8'           => '8.0.0.0 - 8.255.255.255',
	'whois.lacnic.net 190.112.52.16'   => '190.112.52.0/22',
	'whois.lacnic.net 200.160.2.3'     => '200.160.0.0/20',
	'whois.ripe.net 193.0.6.135'       => '193.0.0.0 - 193.0.7.255',
	'whois.ripe.net 8.8.8.8'           => '6.0.0.0 - 9.128.255.255',
	);

my %queries;
open my $fh, '<', $captures or die "Could not open $captures: $!\n";
while( my $line = <$fh> ) {
	chomp $line;
	my( $host, $file, $query ) = split ' ', $line, 3;
	push @{ $queries{$host} }, $query;
	}
close $fh;

foreach my $host ( sort keys %queries ) {
	subtest $host => sub {
		foreach my $query ( @{ $queries{$host} } ) {
			my $server = Local::whois_server->start( host => $host );
			isa_ok $server, 'Local::whois_server';
			$server->serve;

			# if this dies, report it and go on to the next query
			my $result = eval {
				run_command( $program, [ '-h', '127.0.0.1', '-p', $server->port, '--', $query ] );
				} || { exit => -1, stdout => '', stderr => $@ };
			$server->stop;

			is   $result->{exit},   0,                                "<$query> exits with success"
				or diag $result->{stderr};
			like $result->{stdout}, answer_pattern( $host, $query ), "<$query> gets its answer";
			}
		};
	}

done_testing();

# A regex for what HOST's answer to QUERY is about. Some queries have
# flags for the server before the name.
sub answer_pattern {
	my( $host, $query ) = @_;
	my( $name ) = $query =~ m/(\S+)\z/;

	my $range = $ranges{"$host $name"};
	return qr/\Q$range\E/ if defined $range;

	# IANA answers for the top-level domain
	if( $host eq 'whois.iana.org' ) {
		my( $tld ) = $name =~ m/([^.]+)\z/;
		return qr/^domain:\s+\Q$tld\E\s*$/mi;
		}

	return qr/\Q$name\E/i;
	}
