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
