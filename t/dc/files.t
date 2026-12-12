use strict;
use warnings;

use File::Basename qw(basename);
use Test::More;

require './t/lib/common.pl';
skip_without_test_data();

# Each NAME.dc file runs with NAME.stdout.txt and NAME.stderr.txt as
# the expected output, which came from /usr/bin/dc (Gavin D. Howard's
# dc 6.7.6). An optional NAME.args file has command-line arguments to
# put before NAME.dc, one per line, an optional NAME.env file has
# KEY=VALUE environment settings, one per line, and an optional
# NAME.stdin file is standard input, such as for ?.
#
# An optional NAME.todo file says why bin/dc doesn't get that program
# right yet. Its checks are TODO tests until the file goes away.
#
# Line endings are compared as \n, because Windows Perl prints \r\n.

our $TODO;

delete @ENV{ qw(DC_ENV_ARGS DC_LINE_LENGTH DC_EXPR_EXIT DC_DIGIT_CLAMP) };

my $program = 'bin/dc';
my $dir     = 't/data/dc';

sanity_test($program);

my @inputs = sort glob( "$dir/*.dc" );
ok scalar @inputs, "found input files in $dir";

foreach my $input ( @inputs ) {
	( my $base = $input ) =~ s/\.dc\z//;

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

		local $TODO = -e "$base.todo" ? join( ' ', lines("$base.todo") ) : undef;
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
