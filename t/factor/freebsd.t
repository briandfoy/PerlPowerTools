use strict;
use warnings;

use File::Basename qw(basename);
use Test::More;

require './t/lib/common.pl';

my $dir = 't/data/factor';

plan skip_all => "$dir is not in the distribution; run this test from a git clone of the repo"
	unless -d $dir;

require './bin/factor';
require './t/factor/lib/run_status.pl';

# Each NAME.args file in t/data/factor has the command-line arguments
# for one case, one per line, and an optional NAME.stdin file has its
# standard input. NAME.stdout.txt, NAME.stderr.txt, and NAME.exit have
# what FreeBSD's factor did with them. t/data/factor/make-expected.sh
# made all of these on FreeBSD (see t/data/factor/freebsd-source.txt);
# don't edit them by hand.
#
# On Windows, Perl prints \r\n for \n, so line endings are compared as
# \n there. Elsewhere they are compared exactly, because FreeBSD puts
# a \r from standard input into some error messages.

my $program = 'bin/factor';

sanity_test($program);

my @cases = sort glob( "$dir/*.args" );
cmp_ok scalar @cases, '>=', 60, "found the cases in $dir";

foreach my $args_file ( @cases ) {
	( my $base = $args_file ) =~ s/\.args\z//;

	subtest basename($base) => sub {
		foreach my $file ( map { "$base.$_" } qw(stdout.txt stderr.txt exit) ) {
			ok -e $file, "$file exists" or return;
			}

		my @args  = lines( $args_file );
		my $stdin = -e "$base.stdin" ? slurp( "$base.stdin" ) : '';

		my $r = run_command( $program, \@args, $stdin );

		is newlines( $r->{stdout} ), slurp( "$base.stdout.txt" ), 'stdout matches';
		is newlines( $r->{stderr} ), slurp( "$base.stderr.txt" ), 'stderr matches';
		is $r->{exit}, 0, 'exits 0';
		is run_status( \@args, $stdin ), ( lines( "$base.exit" ) )[0], "run returns FreeBSD's status";
		};
	}

done_testing();

# The lines of FILE without their newlines.
sub lines {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	chomp( my @lines = <$fh> );
	return @lines;
	}

# TEXT with \r\n line endings turned into \n on Windows.
sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r\n/\n/g if $^O eq 'MSWin32';
	return $text;
	}

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	return scalar <$fh>;
	}
