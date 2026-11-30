use strict;
use warnings;

=head1 NAME

t/bc-experiment/lib/harness.pl - run bin/bc-experiment in-process

=head1 SYNOPSIS

	require './t/bc-experiment/lib/harness.pl';

	my $r = run_bc( $input, @args );   # { rc, output, error }

	my( $bc, $output, $error ) = new_bc( line_length => 10 );
	$bc->print_number( ... );
	is $$output, ...;

=head1 DESCRIPTION

The subclass PerlPowerTools::bc::Test reads and writes in-memory
filehandles instead of the standard filehandles, so the tests work
the same on every platform. Load bin/bc-experiment before using
these.

=cut

# These change what bc does, so a test that wants one sets it locally
delete @ENV{ qw(BC_ENV_ARGS BC_EXPR_EXIT BC_DIGIT_CLAMP) };

our( $In_fh, $Out_fh, $Err_fh );

{
package PerlPowerTools::bc::Test;
our @ISA = ( 'PerlPowerTools::bc' );
sub input_fh  { $main::In_fh  }
sub output_fh { $main::Out_fh }
sub error_fh  { $main::Err_fh }
}

=over 4

=item * run_bc( INPUT, ARGS )

Call C<run> with ARGS, reading INPUT as standard input. Returns a hash
ref with the return value of C<run> and everything written to standard
output and standard error.

=cut

sub run_bc {
	my( $input, @args ) = @_;
	my( $output, $error ) = ( '', '' );

	open $In_fh,  '<', \$input  or die "Could not open input: $!";
	open $Out_fh, '>', \$output or die "Could not open output: $!";
	open $Err_fh, '>', \$error  or die "Could not open error: $!";

	my $rc = PerlPowerTools::bc::Test->run( @args );

	close $_ for ( $In_fh, $Out_fh, $Err_fh );

	return { rc => $rc, output => $output, error => $error };
	}

=item * run_reference_bc( PROGRAM, INPUT, ARGS )

Run some other bc PROGRAM, such as F</usr/bin/bc>, as a separate
process with ARGS, reading INPUT as standard input. Returns the same
hash ref as C<run_bc>, with the exit status as C<rc>. Use this to
check a table of expected results against the real bc. PROGRAM sees
the same environment, including BC_LINE_LENGTH.

=cut

sub run_reference_bc {
	my( $program, $input, @args ) = @_;
	require IPC::Run3;
	IPC::Run3::run3( [ $program, @args ], \$input, \my $output, \my $error );
	return {
		rc     => $? >> 8,
		output => defined $output ? $output : '',
		error  => defined $error  ? $error  : '',
		};
	}

=item * check_bc( INPUT, ARGS, OUTPUT, ERROR, RC )

Run INPUT with the array ref ARGS through bin/bc-experiment, or through
the program in BC_REFERENCE if that is set, in a subtest that checks
the standard output, standard error, and return value. ERROR defaults
to no error and RC to 0.

=cut

sub check_bc {
	my( $input, $args, $output, $error, $rc ) = @_;
	$error = '' unless defined $error;
	$rc    = 0  unless defined $rc;

	# Quote the program so the test name never starts with a digit,
	# which TAP could mistake for a test number.
	( my $label = $input ) =~ s/\n\z//;
	$label =~ s/\n/\\n/g;
	$label = qq("$label");
	$label = "@$args $label" if @$args;

	my $reference = $ENV{BC_REFERENCE};
	my $r = defined $reference
		? run_reference_bc( $reference, $input, @$args )
		: run_bc( $input, @$args );

	Test::More::subtest( $label => sub {
		Test::More::is( $r->{output}, $output, 'output' );
		Test::More::is( $r->{error},  $error,  'error' );
		Test::More::is( $r->{rc},     $rc,     'return value' );
		} );
	}

=item * run_tables( TABLES )

Each table is an array ref of a label and then cases, which are array
refs of a bc program, its output, its error, and its return value.
Each table is a subtest, and each case goes through C<check_bc> with
the program, plus a newline, as standard input.

=cut

sub run_tables {
	foreach my $table ( @_ ) {
		my( $label, @cases ) = @$table;
		Test::More::subtest( $label => sub {
			foreach my $case ( @cases ) {
				my( $input, $output, $error, $rc ) = @$case;
				check_bc( "$input\n", [], $output, $error, $rc );
				}
			} );
		}
	}

=item * parse_error( MESSAGE, LINE, NAME )

=item * math_error( MESSAGE )

=item * runtime_error( MESSAGE )

The standard error that bc prints for each kind of error. A parse
error has a location, at LINE (default 1) of NAME (default <stdin>).

=cut

sub parse_error {
	my( $message, $line, $name ) = @_;
	$line = 1         unless defined $line;
	$name = '<stdin>' unless defined $name;
	return "\nParse error: $message\n    $name:$line\n\n";
	}

sub math_error    { "\nMath error: $_[0]\n    0: (main)\n\n" }
sub runtime_error { "\nRuntime error: $_[0]\n    0: (main)\n\n" }

=item * new_bc( ARGS )

Make a PerlPowerTools::bc::Test object with ARGS and no input. Returns
the object and references to the strings that collect its standard
output and standard error.

=back

=cut

sub new_bc {
	my( %args ) = @_;
	my( $input, $output, $error ) = ( '', '', '' );

	open $In_fh,  '<', \$input  or die "Could not open input: $!";
	open $Out_fh, '>', \$output or die "Could not open output: $!";
	open $Err_fh, '>', \$error  or die "Could not open error: $!";

	return ( PerlPowerTools::bc::Test->new( %args ), \$output, \$error );
	}

1;
