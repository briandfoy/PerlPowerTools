use strict;
use warnings;

use File::Basename qw(basename);
use Test::More;

require './t/lib/common.pl';
require './t/whois/lib/harness.pl';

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
