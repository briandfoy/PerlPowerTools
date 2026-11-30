use strict;
use warnings;

use File::Basename qw(basename);
use File::Spec::Functions qw(catfile);
use Test::More;

require './t/lib/common.pl';

# Each NAME.bc file runs with NAME.stdout.txt and NAME.stderr.txt as
# the expected output. An optional NAME.args file has command-line
# arguments to put before NAME.bc, one per line, and an optional
# NAME.env file has KEY=VALUE environment settings, one per line.

delete $ENV{BC_DEBUG};
delete $ENV{BC_LINE_LENGTH};

my $program = 'bin/bc-experiment';
my $dir     = catfile( qw(t data bc-experiment) );

sanity_test($program);

my @inputs = sort glob( catfile( $dir, '*.bc' ) );
ok scalar @inputs, "found input files in $dir";

foreach my $input ( @inputs ) {
	( my $base = $input ) =~ s/\.bc\z//;

	subtest basename($input) => sub {
		my %expected;
		foreach my $stream ( qw(stdout stderr) ) {
			my $file = "$base.$stream.txt";
			ok -e $file, "$file exists" or return;
			$expected{$stream} = slurp( $file );
			}

		my @args = lines("$base.args");
		my %env  = map { split /=/, $_, 2 } lines("$base.env");
		local @ENV{ keys %env } = values %env;

		my $r = run_command( $program, [ @args, $input ], '' );
		is $r->{stdout}, $expected{stdout}, 'stdout matches';
		is $r->{stderr}, $expected{stderr}, 'stderr matches';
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

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}
