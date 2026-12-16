use strict;
use warnings;

use File::Basename qw(basename);
use File::Copy qw(copy);
use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';
skip_without_test_data();

# Each NAME.args file in t/data/sum is a case. It has the command-line
# arguments, one per line, and may be empty. The input files are in
# t/data/sum/input, and the arguments name them relative to the root
# of the repo, which is where the tests run.
#
# The expected output is in NAME.stdout.txt and NAME.stderr.txt, and
# the expected exit status is in NAME.exit. The reference is FreeBSD's
# usr.bin/cksum at revision e9ac41698b2f322d55ccf9da50a3596edb2c1800
# (2024-07-15): cksum.c, sum1.c, sum2.c, crc.c, crc32.c, print.c, and
# cksum.1, with libc's getopt.c and err.c for the messages.
#
# Every expected file was captured from the macOS 15.7 /usr/bin/sum
# and /usr/bin/cksum (one binary, file_cmds-457.140.3), run with the
# bare program name as argv[0], and then checked against the FreeBSD
# source. None had to be derived from the source instead, because
# FreeBSD and macOS agree on every case here. The checksums were also
# recomputed from FreeBSD's algorithms and match. The directory cases
# also assume that FreeBSD's read(2) on a directory fails with EISDIR,
# which the source of cksum itself doesn't show.
#
# The exceptions are -a and the usage message, which has -a in it.
# FreeBSD's cksum has no -a. PerlPowerTools keeps it from its older
# cksum, in the style of OpenBSD's cksum -a (bin/md5/md5.c 1.99): an
# unknown name and the output format follow OpenBSD, and the digests
# were checked with the macOS md5 command.
#
# An optional NAME.program file names the program to run, sum or
# cksum. Without it, the program is sum. On BSD, sum and cksum are the
# same binary, and it picks its behavior from the name it was run as.
# Until there is a bin/cksum, the cksum cases run a copy of bin/sum
# named cksum.
#
# An optional NAME.stdin file is standard input. Without it, standard
# input is empty.
#
# An optional NAME.skip file has lines of "OSNAME: reason". The case
# is skipped when $^O is OSNAME.
#
# An optional NAME.todo file says why bin/sum doesn't get that case
# right yet. Its checks are TODO tests until the file goes away.
#
# Line endings are compared as \n, because Windows Perl prints \r\n.

our $TODO;

my $dir = 't/data/sum';

my %programs = (
	sum   => 'bin/sum',
	cksum => cksum_program(),
	);

sanity_test( $programs{sum} );

my @cases = sort glob( "$dir/*.args" );
ok scalar @cases, "found cases in $dir";

foreach my $case ( @cases ) {
	( my $base = $case ) =~ s/\.args\z//;

	subtest basename($base) => sub {
		my %skip = map { split /:\s*/, $_, 2 } lines("$base.skip");
		plan skip_all => $skip{$^O} if exists $skip{$^O};

		my %expected;
		foreach my $stream ( qw(stdout stderr) ) {
			my $file = "$base.$stream.txt";
			ok -e $file, "$file exists" or return;
			$expected{$stream} = newlines( slurp( $file ) );
			}
		ok -e "$base.exit", "$base.exit exists" or return;
		my( $exit ) = lines("$base.exit");

		my( $name ) = -e "$base.program" ? lines("$base.program") : 'sum';
		my $program = $programs{$name};
		ok defined $program, "know how to run $name" or return;

		my @args  = lines($case);
		my $stdin = -e "$base.stdin" ? slurp("$base.stdin") : '';

		my $r = run_command( $program, \@args, $stdin );

		local $TODO = -e "$base.todo" ? join( ' ', lines("$base.todo") ) : undef;
		is newlines( $r->{stdout} ), $expected{stdout}, 'stdout matches';
		is newlines( $r->{stderr} ), $expected{stderr}, 'stderr matches';
		is $r->{exit}, $exit, "exit status is $exit";
		};
	}

done_testing();

# bin/cksum if there is one, otherwise a copy of bin/sum named cksum,
# since bin/sum acts like cksum when its name has cksum in it.
sub cksum_program {
	return 'bin/cksum' if -e 'bin/cksum';
	my $copy = catfile( tempdir( CLEANUP => 1 ), 'cksum' );
	copy( 'bin/sum', $copy ) or die "Could not copy bin/sum to <$copy>: $!";
	return $copy;
	}

# The lines of FILE without their newlines, or nothing if FILE does
# not exist.
sub lines {
	my( $file ) = @_;
	return unless -e $file;
	open my $fh, '<', $file or die "Could not open <$file>: $!";
	chomp( my @lines = <$fh> );
	s/\r\z// for @lines;
	return @lines;
	}

# TEXT with \r\n line endings turned into \n.
sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r\n/\n/g;
	return $text;
	}

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}
