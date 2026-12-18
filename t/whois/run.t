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
	my $result = run_whois( { respond_delay => $timeout + 3 }, 'example.com' );
	is $result->{exit},   71, 'whois exits with EX_OSERR';
	is $result->{stderr}, 'whois: read(): ' . strerror(ETIMEDOUT) . "\n", 'whois reports a timeout';
	};

subtest 'theperlreview.com' => sub {
	# the registrar's answer, as Cloudflare's server sent it
	my $file = 't/data/whois/theperlreview_com.server2';
	open my $fh, '<:raw', $file or die "Could not open $file: $!\n";
	my $response = do { local $/; <$fh> };
	close $fh;

	my $result = run_whois( { response => $response }, 'theperlreview.com' );

	# whois stops after the "Last update" line and adds a newline
	my( $expected ) = $response =~ m/\A(.*?^>>> Last update [^\n]*\n)/ms;
	is $result->{exit},   0,             'whois exits with success';
	is $result->{stderr}, '',            'whois reports no errors';
	is $result->{stdout}, "$expected\n", 'whois prints the answer without the legal text';
	};

subtest 'a domain that does not exist' => sub {
	my $domain = 'no-such-domain-q7x2v9k4.com';
	my $result = run_whois( { host => 'whois.verisign-grs.com' }, "domain $domain" );

	# the lookup worked, so this isn't an error
	is   $result->{exit},   0,  'whois exits with success';
	is   $result->{stderr}, '', 'whois reports no errors';
	like $result->{stdout}, qr/\ANo match for domain "\Q$domain\E"/i, 'whois says there is no match';
	};

subtest 'an empty answer' => sub {
	my $result = run_whois( { response => '' }, 'example.com' );
	is $result->{exit},   0,  'whois exits with success';
	is $result->{stderr}, '', 'whois reports no errors';
	is $result->{stdout}, '', 'whois prints nothing';
	};

subtest 'an answer with no newline at the end' => sub {
	my $response = "Domain Name: EXAMPLE.COM\nDNSSEC: unsigned";
	my $result = run_whois( { response => $response }, 'example.com' );
	is $result->{exit},   0,         'whois exits with success';
	is $result->{stderr}, '',        'whois reports no errors';
	is $result->{stdout}, $response, 'whois prints the last line as it is';
	};

subtest 'a server name that does not resolve' => sub {
	# a DNS label has at most 63 characters, so this fails without
	# asking a name server, which can take a long time
	my $host   = ( 'x' x 64 ) . '.example.com';
	my $result = run_command( $program, [ '-h', $host, 'example.com' ] );
	is $result->{exit},   68, 'whois exits with EX_NOHOST';
	is $result->{stderr}, "whois: $host: Name does not resolve\n", 'whois names the server';
	is $result->{stdout}, '', 'whois prints nothing to standard output';
	};

subtest 'several names' => sub {
	my $result = run_whois( { host => 'whois.cloudflare.com' },
		'theperlreview.com', 'perlpowertools.com' );
	is $result->{exit},   0,  'whois exits with success';
	is $result->{stderr}, '', 'whois reports no errors';
	is_deeply [ domains_in( $result->{stdout} ) ],
		[ 'THEPERLREVIEW.COM', 'PERLPOWERTOOLS.COM' ],
		'whois prints the answers in order';
	};

subtest 'an error stops the rest of the names' => sub {
	# The server takes one connection and refuses the rest. On
	# Windows, whois inherits the server's socket, which keeps the
	# port open, so there the second connection times out instead.
	my $message = strerror(ETIMEDOUT);
	my $result = run_whois( { host => 'whois.cloudflare.com', clients => 1 },
		'theperlreview.com', 'perlpowertools.com', 'enhydraservices.com' );
	is $result->{exit},   71, 'whois exits with EX_OSERR';
	like $result->{stderr}, qr/\Awhois: (?:connect|read)\(\): \Q$message\E\n\z/,
		'whois reports only the first error';
	is_deeply [ domains_in( $result->{stdout} ) ], [ 'THEPERLREVIEW.COM' ],
		'whois prints the answer from before the error';
	};

done_testing();

# The domains that whois printed answers for
sub domains_in {
	my( $output ) = @_;
	return $output =~ m/^Domain Name: (\S+)/mg;
	}

# Start a test server with these options, run whois against it with
# these names, and stop the server. Return the result of run_command.
sub run_whois {
	my( $options, @names ) = @_;

	my $server = Local::whois_server->start( %$options );
	isa_ok $server, 'Local::whois_server';

	$server->serve;

	# if this dies, the error fails the caller's tests, and the rest go on
	my $result = eval {
		run_command( $program, [ '-h', '127.0.0.1', '-p', $server->port, @names ] );
		} || { exit => -1, stdout => '', stderr => $@ };
	$server->stop;

	return $result;
	}
