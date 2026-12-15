use strict;
use warnings;

use File::Basename qw(basename);
use Test::More;

require './t/lib/common.pl';

skip_without_test_data();

my $program = 'bin/factor';
my $dir     = 't/data/factor';

sanity_test($program);

{
	local $0 = $program;
	require "./$program";
}

# A subclass that reads standard input from $Input and prints to
# $Output and $Error. It opens each handle the first time factor asks
# for it, so a case gets new ones when it localizes the handles.
{
package Local::factor;
our @ISA = ( 'PerlPowerTools::factor' );

our( $Input, $Output, $Error ) = ( '', '', '' );
our( $in_fh, $out_fh, $err_fh );

sub input_fh {
	unless( defined $in_fh ) { open $in_fh, '<', \$Input }
	$in_fh;
	}

sub output_fh {
	unless( defined $out_fh ) { open $out_fh, '>', \$Output }
	$out_fh;
	}

sub error_fh {
	unless( defined $err_fh ) { open $err_fh, '>', \$Error }
	$err_fh;
	}

sub exit { $_[1] }
}

# Each NAME.args file in t/data/factor has the command-line arguments
# for one case, one per line, and an optional NAME.stdin file has its
# standard input. NAME.stdout.txt, NAME.stderr.txt, and NAME.exit have
# what FreeBSD's factor did with them. t/data/factor/make-expected.sh
# made all of these on FreeBSD (see t/data/factor/freebsd-source.txt);
# don't edit them by hand.
#
# The cases run in this process with standard input and output in
# memory, so factor gets and prints the same bytes on every platform.

my @cases = sort glob( "$dir/*.args" );
cmp_ok scalar @cases, '>=', 60, "found the cases in $dir";

foreach my $args_file ( @cases ) {
	( my $base = $args_file ) =~ s/\.args\z//;

	subtest basename($base) => sub {
		foreach my $file ( map { "$base.$_" } qw(stdout.txt stderr.txt exit) ) {
			ok -e $file, "$file exists" or return;
			}

		my @args  = lines( $args_file );

		local $Local::factor::Input = -e "$base.stdin" ? slurp( "$base.stdin" ) : '';
		local( $Local::factor::Output, $Local::factor::Error ) = ( '', '' );
		local( $Local::factor::in_fh, $Local::factor::out_fh, $Local::factor::err_fh );

		my $exit = Local::factor->run( @args );

		is $Local::factor::Output, slurp( "$base.stdout.txt" ), 'stdout matches';
		is $Local::factor::Error,  slurp( "$base.stderr.txt" ), 'stderr matches';
		is $exit, ( lines( "$base.exit" ) )[0], "run returns FreeBSD's status";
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

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	return scalar <$fh>;
	}
