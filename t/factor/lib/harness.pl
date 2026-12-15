use strict;
use warnings;

# A subclass that reads standard input from a string and captures
# what it prints
{
package Local::factor;
our @ISA = ( 'PerlPowerTools::factor' );

our( $Input, $Output, $Error );

sub input_fh  { open my $fh, '<',  \$Input  or die; $fh }
sub output_fh { open my $fh, '>>', \$Output or die; $fh }
sub error_fh  { open my $fh, '>>', \$Error  or die; $fh }

sub run {
	my( $class, $stdin, @args ) = @_;

	local $Input  = defined $stdin ? $stdin : '';
	local $Output = '';
	local $Error  = '';

	my $exit = $class->SUPER::run( @args );

	return { exit => $exit, stdout => $Output, stderr => $Error };
	}
}

1;
