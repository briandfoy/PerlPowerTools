use strict;
use warnings;

# Call factor's run() in this process with ARGS and STDIN, throw its
# output away, and return the status it returns.
sub run_status {
	my( $args, $stdin ) = @_;
	$stdin = '' unless defined $stdin;
	my $out = '';
	open my $in_fh,  '<', \$stdin or die "in-memory stdin: $!";
	open my $out_fh, '>', \$out   or die "in-memory output: $!";
	no warnings 'redefine';
	local *PerlPowerTools::factor::input_fh  = sub { $in_fh };
	local *PerlPowerTools::factor::output_fh = sub { $out_fh };
	local *PerlPowerTools::factor::error_fh  = sub { $out_fh };
	return PerlPowerTools::factor->run( @$args );
	}

1;
