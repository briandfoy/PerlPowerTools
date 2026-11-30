use strict;
use warnings;

use File::Basename qw(basename);
use File::Spec::Functions qw(catfile);
use Test::More;

require './t/lib/common.pl';

delete $ENV{BC_DEBUG};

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

		my $r = run_command( $program, [ $input ], '' );
		is $r->{stdout}, $expected{stdout}, 'stdout matches';
		is $r->{stderr}, $expected{stderr}, 'stderr matches';
		};
	}

done_testing();

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}
