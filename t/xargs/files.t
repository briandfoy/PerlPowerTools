use strict;
use warnings;

use File::Basename qw(basename);
use Test::More;

require './t/lib/common.pl';
skip_without_test_data();

# Each NAME.args file is one case, with the command-line arguments
# for xargs, one per line. An argument that is exactly PERL becomes
# $^X, so the utilities are Perl one-liners that run anywhere.
#
# The reference is FreeBSD's xargs: usr.bin/xargs/xargs.c,
# strnsubst.c, and xargs.1 in freebsd-src main, where the last commit
# to xargs.c is a7fa987abe1f ("xargs: Limit -n to {ARG_MAX}",
# 2025-07-26).
#
# The expected output in NAME.stdout.txt and NAME.stderr.txt, and the
# exit status in NAME.exit (0 if there is no file), was captured from
# macOS 15.7.9 /usr/bin/xargs (Apple's copy of FreeBSD xargs) wherever
# the FreeBSD source does the same thing. In that output, the path to
# perl was replaced with PERL, and the same happens to bin/xargs's
# output here. An optional NAME.stdin file is standard input.
#
# The expected output of these cases was derived by tracing the
# FreeBSD source by hand instead: eof_string_first, L_and_n, n_and_L,
# L_blank_lines, L_trailing_blank, replace_blank_lines,
# L_1_blank_line, and x_double_space. Except for eof_string_first,
# macOS agrees with them when COMMAND_MODE=legacy.
#
# An optional NAME.skip file has lines of "OSNAME reason", and the
# case is skipped when $^O is OSNAME.
#
# An optional NAME.todo file says why bin/xargs doesn't get that case
# right yet. Its checks are TODO tests until the file goes away.
#
# There are no cases for -p or -o, since both use /dev/tty, and -p
# would wait for an answer when the tests run from a terminal.
#
# Line endings are compared as \n, because Windows Perl prints \r\n.

our $TODO;

# POSIXLY_CORRECT changes FreeBSD's getopt message for a bad option.
delete @ENV{ qw(COMMAND_MODE POSIXLY_CORRECT) };

my $program = 'bin/xargs';
my $dir     = 't/data/xargs';

sanity_test($program);

my @cases = sort glob( "$dir/*.args" );
ok scalar @cases, "found cases in $dir";

foreach my $case ( @cases ) {
	( my $base = $case ) =~ s/\.args\z//;

	subtest basename($base) => sub {
		foreach my $line ( lines("$base.skip") ) {
			my( $os, $reason ) = split /\s+/, $line, 2;
			plan skip_all => $reason if $os eq $^O;
			}

		my %expected;
		foreach my $stream ( qw(stdout stderr) ) {
			my $file = "$base.$stream.txt";
			ok -e $file, "$file exists" or return;
			$expected{$stream} = newlines( slurp( $file ) );
			}
		$expected{exit} = -e "$base.exit" ? ( lines("$base.exit") )[0] : 0;

		my @args  = map { $_ eq 'PERL' ? $^X : $_ } lines("$base.args");
		my $stdin = -e "$base.stdin" ? newlines( slurp("$base.stdin") ) : '';

		my $r = run_command( $program, \@args, $stdin );

		local $TODO = -e "$base.todo" ? join( ' ', lines("$base.todo") ) : undef;
		is unperl( $r->{stdout} ), $expected{stdout}, 'stdout matches';
		is unperl( $r->{stderr} ), $expected{stderr}, 'stderr matches';
		is $r->{exit}, $expected{exit}, "exit status is $expected{exit}";
		};
	}

done_testing();

# The lines of FILE without their newlines, or nothing if FILE does
# not exist.
sub lines {
	my( $file ) = @_;
	return unless -e $file;
	open my $fh, '<', $file or die "Could not open <$file>: $!";
	chomp( my @lines = <$fh> );
	return @lines;
	}

# TEXT with \r\n line endings turned into \n.
sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r\n/\n/g;
	return $text;
	}

# TEXT with newlines fixed and the path to perl turned into PERL.
sub unperl {
	my $text = newlines( $_[0] );
	$text =~ s/\Q$^X\E/PERL/g;
	return $text;
	}

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}
