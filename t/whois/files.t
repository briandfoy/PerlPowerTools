use strict;
use warnings;

use File::Basename qw(basename);
use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use IO::Socket::INET;
use IPC::Open3 qw(open3);
use IPC::Run3 qw(run3);
use Symbol qw(gensym);
use Test::More;

require './t/lib/common.pl';

# Each NAME.args file in t/data/whois is a case. bin/whois runs with
# those arguments, one per line, against a fake whois server (see
# t/whois/lib/fake_server.pl) on 127.0.0.1. The server has two ports,
# and NAME.server0 and NAME.server1 are what each one sends back. An
# optional NAME.env file has KEY=VALUE environment settings, one per
# line. WHOIS_SERVER and RA_SERVER are unset unless it sets them.
#
# NAME.stdout.txt, NAME.stderr.txt, NAME.exit, and NAME.queries (what
# the fake servers got, port index first) are the expected results.
# Instead of NAME.stderr.txt, a case may have NAME.stderr.like, a
# regular expression, for text that depends on errno.
#
# The reference is current FreeBSD: usr.bin/whois/whois.c at commit
# 0b8224d1 (2023-11-27) and whois.1 at bdcbfde3 (2023-11-27). Most
# expected results came from running the macOS whois, /usr/bin/whois
# from adv_cmds-235 on macOS 15.7, against the fake server. Apple's
# whois.c is FreeBSD's with a different DEFAULT_PORT ("nicname", also
# port 43) and some connect() details, and every case that came from
# it is one where macOS and FreeBSD agree. A case with a NAME.source
# file is one where they don't, and its expected results came from
# reading the FreeBSD source instead; that file says which source.
# See plans/whois.md, "macOS differs".
#
# The files may use these placeholders, which the test fills in:
#
#	%PORT0%, %PORT1%   the fake server's ports
#	%CLOSED_PORT%      a port that nothing listens on
#	%ETIMEDOUT%        the local text for ETIMEDOUT; BSD whois reports
#	                   that when it can't connect to any address
#
# The first server is always "localhost" and referrals go to
# "127.0.0.1", since whois ignores a referral to the hostname it just
# asked. macOS whois crashes when it sends a query without a space to
# a numeric host without -S (its getaddrinfo leaves ai_canonname
# NULL), so the captured cases that follow a referral use queries
# with a space. FreeBSD doesn't crash; numeric_host_plain and
# recurse_numeric_plain check that.
#
# An optional NAME.todo file says why bin/whois doesn't get that case
# right yet. Its checks are TODO tests until the file goes away. If
# the reason starts with "SKIP", the case doesn't run at all, because
# running it would reach the network (such as when bin/whois would
# pick a real whois server); those are TODO-skipped instead.
#
# Line endings are compared as \n, because the servers send \r\n and
# Windows Perl adds another \r.

our $TODO;

my $program = 'bin/whois';
my $dir     = 't/data/whois';

sanity_test($program);

my @cases = sort glob( "$dir/*.args" );
ok scalar @cases, "found cases in $dir";

foreach my $args_file ( @cases ) {
	( my $base = $args_file ) =~ s/\.args\z//;

	subtest basename($base) => sub {
		my $stderr_file = -e "$base.stderr.like" ? "$base.stderr.like" : "$base.stderr.txt";
		foreach my $file ( map( { "$base.$_" } qw(stdout.txt exit queries) ), $stderr_file ) {
			ok -e $file, "$file exists" or return;
			}
		note( 'expected results from source: ', join ' ', case_lines("$base.source") )
			if -e "$base.source";

		my $todo = -e "$base.todo" ? join( ' ', case_lines("$base.todo") ) : undef;
		if( defined $todo and $todo =~ m/\ASKIP\b/ ) {
			TODO: {
				local $TODO;
				todo_skip $todo, 4;
				}
			return;
			}

		my $r = run_case( [ $^X, $program ], $base );
		my $v = $r->{values};

		my $exit = slurp("$base.exit");
		$exit =~ s/\s+//g;

		local $TODO = $todo;
		is newlines( $r->{stdout} ), fill( slurp("$base.stdout.txt"), $v ), 'stdout matches';
		if( $stderr_file =~ m/\.like\z/ ) {
			my( $pattern ) = case_lines($stderr_file);
			like newlines( $r->{stderr} ), qr/$pattern/, 'stderr matches';
			}
		else {
			is newlines( $r->{stderr} ), fill( slurp($stderr_file), $v ), 'stderr matches';
			}
		is $r->{exit}, $exit, "exit status is $exit";
		is $r->{queries}, fill( slurp("$base.queries"), $v ), 'servers got the right queries';
		};
	}

done_testing();

# Run the case at BASE (such as t/data/whois/basic) with COMMAND (an
# array reference, such as [ $^X, 'bin/whois' ]) and return a hash
# reference with stdout, stderr, exit, signal, queries (the server
# log as one string), and values (the placeholders for this run).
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

# Start t/whois/lib/fake_server.pl with two ports, which listens on
# 127.0.0.1 and logs the queries it gets. RESPONSES maps a port index
# to the file it sends, and the server replaces %NAME% with VALUE from
# SET in its responses. This returns a hash reference with pid, ports
# (an array reference), log, and out.
sub start_server {
	my( %args ) = @_;
	my $responses = $args{responses} || {};
	my $set       = $args{set} || {};

	my $dir = tempdir( CLEANUP => 1 );
	my $log = catfile( $dir, 'queries.log' );

	my @command = (
		$^X, catfile( qw(t whois lib fake_server.pl) ),
		'--ports', 2, '--log', $log,
		map( { ( '--response', "$_=$responses->{$_}" ) } sort keys %$responses ),
		map( { ( '--set', "$_=$set->{$_}" ) } sort keys %$set ),
		);

	my $out = gensym;
	my $pid = open3( my $in, $out, undef, @command );
	close $in;

	my $line = <$out>;
	die "fake whois server did not start\n"
		unless defined $line and $line =~ m/\Aports: ([0-9 ]+)/;

	return { pid => $pid, ports => [ split ' ', $1 ], log => $log, out => $out };
	}

# The log lines of the queries that the server got, without their
# line endings, in the order it got them.
sub server_queries {
	my( $server ) = @_;
	return unless -e $server->{log};
	open my $fh, '<:raw', $server->{log} or die "Could not open <$server->{log}>: $!";
	chomp( my @lines = <$fh> );
	s/\r\z// for @lines;
	return @lines;
	}

sub stop_server {
	my( $server ) = @_;
	return unless $server->{pid};
	kill 'KILL', $server->{pid};
	waitpid $server->{pid}, 0;
	close $server->{out};
	delete $server->{pid};
	}

# A port on 127.0.0.1 that nothing listens on, as far as we can tell.
# It was free a moment ago.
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

# The placeholders that the case files may use, and their values for
# this server (see the list at the top).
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

# Replace the placeholders in TEXT.
sub fill {
	my( $text, $values ) = @_;
	return $text unless defined $text;
	$text =~ s/(%[A-Z0-9_]+%)/exists $values->{$1} ? $values->{$1} : $1/ge;
	return $text;
	}

# The lines of FILE without their line endings, or nothing if FILE
# does not exist.
sub case_lines {
	my( $file ) = @_;
	return unless -e $file;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	chomp( my @lines = <$fh> );
	s/\r\z// for @lines;
	return @lines;
	}

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}

# TEXT with each run of carriage returns before a newline removed,
# since whois servers send CRLF and Windows Perl adds another CR.
sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r+\n/\n/g;
	return $text;
	}
