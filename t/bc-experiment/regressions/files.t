use strict;
use warnings;

use File::Basename qw(basename);
use Test::More;

require './t/lib/common.pl';

# Each NAME.bc file runs with NAME.stdout.txt and NAME.stderr.txt as
# the expected output. An optional NAME.args file has command-line
# arguments to put before NAME.bc, one per line, an optional NAME.env
# file has KEY=VALUE environment settings, one per line, and an
# optional NAME.stdin file is standard input, such as for read().
#
# So that this works on Windows too, the paths use / (which Perl
# accepts there), because the expected parse errors include the path
# as bin/bc-experiment got it, and line endings are compared as \n,
# because Windows Perl prints \r\n.

delete $ENV{BC_DEBUG};
delete @ENV{ qw(BC_LINE_LENGTH BC_ENV_ARGS BC_EXPR_EXIT BC_DIGIT_CLAMP) };

my $program = 'bin/bc-experiment';
my $dir     = 't/data/bc-experiment';

sanity_test($program);

my @inputs = sort glob( "$dir/*.bc" );
ok scalar @inputs, "found input files in $dir";

foreach my $input ( @inputs ) {
	( my $base = $input ) =~ s/\.bc\z//;

	subtest basename($input) => sub {
		my %expected;
		foreach my $stream ( qw(stdout stderr) ) {
			my $file = "$base.$stream.txt";
			ok -e $file, "$file exists" or return;
			$expected{$stream} = newlines( slurp( $file ) );
			}

		my @args = lines("$base.args");
		my %env  = map { split /=/, $_, 2 } lines("$base.env");
		local @ENV{ keys %env } = values %env;

		my $stdin = -e "$base.stdin" ? slurp("$base.stdin") : '';

		my $r = run_command( $program, [ @args, $input ], $stdin );
		is newlines( $r->{stdout} ), $expected{stdout}, 'stdout matches';
		is newlines( $r->{stderr} ), $expected{stderr}, 'stderr matches';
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

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}
