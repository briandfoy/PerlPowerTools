use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';
require './t/bc-experiment/lib/harness.pl';

# Tests for printing numbers and text: obase, leading zeros, and
# breaking long lines with a backslash. The expected output comes
# from /usr/bin/bc (Gavin D. Howard's bc 6.7.6), mostly run with
# BC_LINE_LENGTH=10 to keep the cases short. The rules for which
# characters can break come from print functions in bc's src/num.c.
#
# To check the bc programs in 'line breaks in bc programs' against a
# real bc instead of bin/bc-experiment, set BC_REFERENCE:
#
#	BC_REFERENCE=/usr/bin/bc prove t/bc-experiment/output.t

delete $ENV{BC_DEBUG};
delete $ENV{BC_LINE_LENGTH};

my $program   = 'bin/bc-experiment';
my $class     = 'PerlPowerTools::bc';
my $reference = $ENV{BC_REFERENCE};

sanity_test($program);

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	can_ok( $class, qw(print_number print_text) );
	};

sub N { PerlPowerTools::bc::Number->from_string( $_[0] ) }

my $two_300 = '2037035976334486086268445688409378161051468393665936250636140449354381299763336706183397376';

subtest 'default line length' => sub {
	my( $bc, $output ) = new_bc();
	$bc->print_number( N($two_300), newline => 1 );
	is $$output,
		"20370359763344860862684456884093781610514683936659362506361404493543\\\n" .
		"81299763336706183397376\n",
		'the digits of 2^300 break after 68 characters';
	};

subtest 'no line length' => sub {
	my( $bc, $output ) = new_bc( line_length => 0 );
	$bc->print_number( N($two_300), newline => 1 );
	is $$output, "$two_300\n", 'line length 0 does not break lines';
	};

subtest 'numbers with a newline' => sub {
	my @tuples = (
		[ '123456789',           "123456789\n" ],
		[ '1234567890',          "12345678\\\n90\n" ],
		[ '12345678901234567',   "12345678\\\n901234567\n" ],
		[ '1234567890123456789', "12345678\\\n90123456\\\n789\n" ],
		[ '-12345678',           "-12345678\n" ],
		[ '0.12345678',          ".12345678\n" ],
		);
	foreach my $tuple ( @tuples ) {
		my( $number, $expected ) = @$tuple;
		my( $bc, $output ) = new_bc( line_length => 10 );
		$bc->print_number( N($number), newline => 1 );
		is $$output, $expected, "'$number' with line length 10";
		}
	};

subtest 'numbers without a newline' => sub {
	my( $bc, $output ) = new_bc( line_length => 10 );
	$bc->print_number( N('123456789') );
	$bc->print_text( "\n" );
	is $$output, "12345678\\\n9\n", 'the last digit can break without a newline';

	( $bc, $output ) = new_bc( line_length => 10 );
	$bc->print_number( N('12345678') );
	$bc->print_text( "\n" );
	is $$output, "12345678\n", 'eight digits fit';

	( $bc, $output ) = new_bc( line_length => 10 );
	$bc->print_number( N($_) ) for 1 .. 11;
	$bc->print_text( "\n" );
	is $$output, "12345678\\\n91011\n", 'numbers share the line';
	};

subtest 'text and the column' => sub {
	my( $bc, $output ) = new_bc( line_length => 10 );
	$bc->print_text( 'abcd' );
	$bc->print_number( N('1234567'), newline => 1 );
	is $$output, "abcd1234\\\n567\n", 'text counts toward the column';

	( $bc, $output ) = new_bc( line_length => 10 );
	$bc->print_text( 'abcd' );
	$bc->print_number( N('12345'), newline => 1 );
	is $$output, "abcd12345\n", 'text and a number fit';

	( $bc, $output ) = new_bc( line_length => 10 );
	$bc->print_text( "abcdefghijklmnop\n" );
	is $$output, "abcdefghijklmnop\n", 'text does not break';

	( $bc, $output ) = new_bc( line_length => 10 );
	$bc->print_text( "abcdefgh\n" );
	$bc->print_number( N('123456789'), newline => 1 );
	is $$output, "abcdefgh\n123456789\n", 'a newline in text resets the column';
	};

subtest 'other bases' => sub {
	my @tuples = (
		[ 100, '12345678',  " 12 34 5\\\n6 78\n" ],
		[ 100, '123456789', " 01 23 4\\\n5 67 89\n" ],
		[ 16,  '1267650600228229401496703205376',
			"10000000\\\n00000000\\\n00000000\\\n00\n" ],
		);
	foreach my $tuple ( @tuples ) {
		my( $obase, $number, $expected ) = @$tuple;
		my( $bc, $output ) = new_bc( line_length => 10, obase => $obase );
		$bc->print_number( N($number), newline => 1 );
		is $$output, $expected, "obase=$obase; $number with line length 10";
		}
	};

subtest 'leading zero' => sub {
	my( $bc, $output ) = new_bc( leading_zero => 1 );
	$bc->print_number( N('.5'), newline => 1 );
	is $$output, "0.5\n", 'leading_zero prints 0.5';
	};

subtest 'line breaks in bc programs' => sub {
	my $one_68  = '1' . ( '0' x 68 );
	my $one_69  = '1' . ( '0' x 69 );
	my $broken  = '1' . ( '0' x 67 ) . "\\\n00\n";

	my @cases = (
		# BC_LINE_LENGTH  args     program                          expected output
		[ undef,          [],      '10^68',                         "$one_68\n" ],
		[ undef,          [],      '10^69',                         $broken ],
		[ undef,          [],      'obase=3; 24234203287.6065717086879173136243',
			"2022112220221002012201.12110101201100200022221101221122102110121210010\n" ],
		[ undef,          [],      'obase=1000; -2123867570234051817320847781005.545692105235528788',
			"- 002 123 867 570 234 051 817 320 847 781 005.545 692 105 235 528 78\\\n8\n" ],
		[ 3,              [],      '100000',                        "1\\\n0\\\n0\\\n0\\\n00\n" ],
		[ 1,              [],      '10^69',                         $broken ],
		[ 2,              [],      '10^69',                         $broken ],
		[ 'abc',          [],      '10^69',                         $broken ],
		[ 65536,          [],      '10^69',                         $broken ],
		[ 65535,          [],      '10^69',                         "$one_69\n" ],
		[ 0,              [],      '10^69',                         "$one_69\n" ],
		[ '',             [],      '10^69',                         "$one_69\n" ],
		[ undef,          ['-L'],  '10^69',                         "$one_69\n" ],
		[ 10,             [],      'print "abcdefgh"; 5',           "abcdefgh\\\n5\n" ],
		[ 10,             [],      'print "abcdefgh"; 0',           "abcdefgh\\\n0\n" ],
		[ 10,             [],      'obase=16; 4886718345',          "123456789\n" ],
		[ 10,             [],      'obase=16; 305419896.5',         "12345678\\\n.8\n" ],
		[ 5,              [],      'obase=2; .5',                   ".1000\n" ],
		[ 10,             [],      'obase=100; .123456789',         ".12 34 5\\\n6 78 90\n" ],
		[ 10,             ['-z'],  '-.12345678',                    "-0.12345\\\n678\n" ],
		[ 10,             ['-z'],  '.5',                            "0.5\n" ],
		);

	foreach my $case ( @cases ) {
		my( $length, $args, $input, $expected ) = @$case;

		local $ENV{BC_LINE_LENGTH};
		if( defined $length ) { $ENV{BC_LINE_LENGTH} = $length }
		else                  { delete $ENV{BC_LINE_LENGTH} }

		my $r = defined $reference
			? run_reference_bc( $reference, "$input\n", @$args )
			: run_bc( "$input\n", @$args );

		my $label = join ' ',
			( defined $length ? "BC_LINE_LENGTH=$length" : () ), @$args, qq("$input");
		is $r->{output}, $expected, $label;
		is $r->{error},  '',        "$label: no error";
		}
	};

# obase=0 prints in scientific notation and obase=1 in engineering
# notation, with bc's rules for breaking long lines: the e is checked
# only when no newline follows the number, and the - of the exponent
# always is.
subtest 'scientific and engineering notation' => sub {
	my @cases = (
		# BC_LINE_LENGTH, program, expected output
		[ undef, 'obase=0; 0; 1; 5; 12; 123; 1234; 12345',
			"0\n1e0\n5e0\n1.2e1\n1.23e2\n1.234e3\n1.2345e4\n" ],
		[ undef, 'obase=0; 0.5; 0.05; 0.00123; 123.456; -123.456; -0.0042; -0.5',
			"5e-1\n5e-2\n1.23e-3\n1.23456e2\n-1.23456e2\n-4.2e-3\n-5e-1\n" ],
		[ undef, 'obase=0; 100; 10; 1000000; 7.000; 0.000; 1.10; 99.99',
			"1.00e2\n1.0e1\n1.000000e6\n7.000e0\n0\n1.10e0\n9.999e1\n" ],
		[ undef, 'obase=0; 1/3; 2^-10; sqrt(2)',
			"0\n0\n1e0\n" ],
		[ undef, 'obase=0; scale=5; 1/3; -1/3; 2^-10; sqrt(2)',
			"3.3333e-1\n-3.3333e-1\n9.7e-4\n1.41421e0\n" ],
		[ undef, 'obase=0; .000000001234; 10^20; 2^70',
			"1.234e-9\n1.00000000000000000000e20\n1.180591620717411303424e21\n" ],
		[ undef, 'obase=1; 0; 1; 5; 12; 123; 1234; 12345; 999999',
			"0\n1e0\n5e0\n12e0\n123e0\n1.234e3\n12.345e3\n999.999e3\n" ],
		[ undef, 'obase=1; 0.5; 0.05; 0.001; 0.0001; 0.00123; -0.0042',
			"500e-3\n50e-3\n1e-3\n100e-6\n1.23e-3\n-4.2e-3\n" ],
		[ undef, 'obase=1; 100; 10; 1000; 1000000; 123.456; 123456789.987; 10^20',
			"100e0\n10e0\n1.000e3\n1.000000e6\n123.456e0\n123.456789987e6\n100.000000000000000000e18\n" ],
		[ undef, 'obase=1; scale=5; 1/3; 2/3; -1/3; 2^-10',
			"333.33e-3\n666.66e-3\n-333.33e-3\n970e-6\n" ],
		[ undef, 'obase=0; obase; obase=1; obase',
			"0\n1e0\n" ],
		[ undef, 'obase=0; print 12345, " ", 0.5, "\n"',
			"1.2345e4 5e-1\n" ],
		[ undef, 'obase=0; 12; last',
			"1.2e1\n1.2e1\n" ],
		[ undef, 'obase=0; x = 1.5; x$',
			"1e0\n" ],
		[ undef, 'obase=0; 2^300',
			"2.037035976334486086268445688409378161051468393665936250636140449354\\\n381299763336706183397376e90\n" ],
		[ undef, 'obase=1; 2^300',
			"2.037035976334486086268445688409378161051468393665936250636140449354\\\n381299763336706183397376e90\n" ],
		[ undef, 'obase=0; scale=80; 1/3',
			"3.333333333333333333333333333333333333333333333333333333333333333333\\\n3333333333333e-1\n" ],
		[ undef, 'obase=0; scale=67; 1/3',
			"3.333333333333333333333333333333333333333333333333333333333333333333e\\\n-1\n" ],
		[ undef, 'obase=0; scale=66; 2/3',
			"6.66666666666666666666666666666666666666666666666666666666666666666e\\\n-1\n" ],
		[ undef, 'obase=0; scale=66; 1/3',
			"3.33333333333333333333333333333333333333333333333333333333333333333e\\\n-1\n" ],
		[ undef, 'obase=0; scale=68; 1/3',
			"3.3333333333333333333333333333333333333333333333333333333333333333333e\\\n-1\n" ],
		[ undef, 'obase=0; print 10^67, "\n"',
			"1.000000000000000000000000000000000000000000000000000000000000000000\\\n0e67\n" ],
		[ undef, 'obase=0; print 10^66, "\n"',
			"1.000000000000000000000000000000000000000000000000000000000000000000\\\ne66\n" ],
		[ undef, 'obase=0; print 1/10^66, "\n"',
			"0\n" ],
		[ undef, 'obase=0; scale=70; print 1/10^66, "\n"',
			"1.0000e-66\n" ],
		[ undef, 'obase=0; scale=70; 1/10^66',
			"1.0000e-66\n" ],
		[ undef, 'obase=0; scale=70; print 2/3, "\n"',
			"6.666666666666666666666666666666666666666666666666666666666666666666\\\n666e-1\n" ],
		[ 20,   'obase=0; 2^300',
			"2.0370359763344860\\\n862684456884093781\\\n610514683936659362\\\n506361404493543812\\\n997633367061833973\\\n76e90\n" ],
		[ 10,   'obase=1; 123456.5',
			"123.4565e3\n" ],
		[ 10,   'obase=0; 12345678',
			"1.2345678e7\n" ],
		[ 10,   'obase=0; 123456789',
			"1.234567\\\n89e8\n" ],
		[ 10,   'obase=0; 1234567890',
			"1.234567\\\n890e9\n" ],
		[ 10,   'obase=0; print 123456789, "\n"',
			"1.234567\\\n89e8\n" ],
		[ 10,   'obase=0; print 12345678, "\n"',
			"1.234567\\\n8e7\n" ],
		[ 0,    'obase=0; 2^300',
			"2.037035976334486086268445688409378161051468393665936250636140449354381299763336706183397376e90\n" ],
		[ undef, 'obase=0; -(2^300)',
			"-2.03703597633448608626844568840937816105146839366593625063614044935\\\n4381299763336706183397376e90\n" ],
		);
	foreach my $case ( @cases ) {
		my( $length, $input, $expected ) = @$case;

		local $ENV{BC_LINE_LENGTH};
		if( defined $length ) { $ENV{BC_LINE_LENGTH} = $length }
		else                  { delete $ENV{BC_LINE_LENGTH} }

		my $r = defined $reference
			? run_reference_bc( $reference, "$input\n" )
			: run_bc( "$input\n" );

		my $label = join ' ', ( defined $length ? "BC_LINE_LENGTH=$length" : () ), qq("$input");
		is $r->{output}, $expected, $label;
		is $r->{error},  '',        "$label: no error";
		}
	};

subtest 'the check before each number' => sub {
	my( $bc, $output ) = new_bc( line_length => 10 );
	$bc->print_text( 'abcdefgh' );
	$bc->print_number( N('5'), newline => 1 );
	is $$output, "abcdefgh\\\n5\n", 'a number that starts at the limit breaks first';

	( $bc, $output ) = new_bc( line_length => 10 );
	$bc->print_text( 'abcdefg' );
	$bc->print_number( N('5'), newline => 1 );
	is $$output, "abcdefg5\n", 'a number that starts before the limit does not';
	};

done_testing();
