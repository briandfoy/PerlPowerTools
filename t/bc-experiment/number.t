use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';

# Tests for the decimal number class in bin/bc-experiment. The
# expected values come from /usr/bin/bc (Gavin D. Howard's bc 6.7.6).
# Expected values are in the canonical form from as_string: a
# leading zero before the radix point and exactly scale digits after
# it, so the string also shows the scale of the result.

my $program = 'bin/bc-experiment';
my $class   = 'PerlPowerTools::bc::Number';

sanity_test($program);

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	can_ok( $class, qw(
		new from_string as_string scale length is_zero is_negative
		negate add sub mul div mod pow sqrt
		) );
	};

subtest 'from_string' => sub {
	my @tuples = (
		[ '0',     '0'     ],
		[ '100',   '100'   ],
		[ '1.50',  '1.50'  ],
		[ '.5',    '0.5'   ],
		[ '-.5',   '-0.5'  ],
		[ '5.',    '5'     ],
		[ '0.000', '0.000' ],
		[ '-0.0',  '0.0'   ],
		[ '007',   '7'     ],
		);
	foreach my $tuple ( @tuples ) {
		my( $string, $expected ) = @$tuple;
		my $n = $class->from_string($string);
		isa_ok $n, $class, "from_string('$string')";
		is $n->as_string, $expected, "from_string('$string') is $expected";
		}

	foreach my $bad ( '', '.', '-', 'abc', '1.2.3', '1e5', ' 1', '1 ', '+1' ) {
		is $class->from_string($bad), undef, "from_string('$bad') is undef";
		}
	};

subtest 'scale and length' => sub {
	my @tuples = (
		# number    scale length
		[ '0',      0,    1 ],
		[ '0.0',    1,    1 ],
		[ '0.000',  3,    1 ],
		[ '0.001',  3,    1 ],
		[ '.50',    2,    2 ],
		[ '1.000',  3,    4 ],
		[ '1.500',  3,    4 ],
		[ '100',    0,    3 ],
		[ '-12.5',  1,    3 ],
		);
	foreach my $tuple ( @tuples ) {
		my( $string, $scale, $length ) = @$tuple;
		my $n = $class->from_string($string);
		is $n->scale,  $scale,  "scale($string) is $scale";
		is $n->length, $length, "length($string) is $length";
		}
	};

subtest 'zero and sign' => sub {
	ok   $class->from_string('0.00')->is_zero,      '0.00 is zero';
	ok ! $class->from_string('0.01')->is_zero,      '0.01 is not zero';
	ok   $class->from_string('-0.01')->is_negative, '-0.01 is negative';
	ok ! $class->from_string('-0.0')->is_negative,  '-0.0 is not negative';

	is $class->from_string('1.5')->negate->as_string,  '-1.5', 'negate 1.5';
	is $class->from_string('-1.5')->negate->as_string, '1.5',  'negate -1.5';
	is $class->from_string('0.0')->negate->as_string,  '0.0',  'negate 0.0 has no sign';
	};

subtest 'operations' => sub {
	my @tuples = (
		# method  a          b          scale  expected
		[ 'add',  '1.50',    '1',       0,     '2.50' ],
		[ 'add',  '-1.5',    '0.25',    0,     '-1.25' ],
		[ 'sub',  '1.5',     '1.5',     0,     '0.0' ],
		[ 'sub',  '1',       '2.125',   0,     '-1.125' ],

		[ 'mul',  '1.25',    '1.25',    0,     '1.56' ],
		[ 'mul',  '1.25',    '1.25',    3,     '1.562' ],
		[ 'mul',  '1.25',    '1.25',    10,    '1.5625' ],
		[ 'mul',  '0.05',    '0.05',    1,     '0.00' ],
		[ 'mul',  '-3',      '5',       0,     '-15' ],
		[ 'mul',  '-1.25',   '1.25',    0,     '-1.56' ],

		[ 'div',  '7',       '2',       0,     '3' ],
		[ 'div',  '-7',      '2',       0,     '-3' ],
		[ 'div',  '-7',      '2',       2,     '-3.50' ],
		[ 'div',  '1',       '3',       5,     '0.33333' ],
		[ 'div',  '-1',      '3',       0,     '0' ],
		[ 'div',  '15',      '0.5',     0,     '30' ],
		[ 'div',  '1.5',     '0.25',    3,     '6.000' ],

		[ 'mod',  '29',      '5',       0,     '4' ],
		[ 'mod',  '15',      '3',       0,     '0' ],
		[ 'mod',  '-7',      '3',       0,     '-1' ],
		[ 'mod',  '-7',      '3',       2,     '-0.01' ],
		[ 'mod',  '10',      '3.5',     0,     '3.0' ],
		[ 'mod',  '10',      '3.5',     1,     '0.20' ],
		[ 'mod',  '7.25',    '2',       0,     '1.25' ],
		[ 'mod',  '7.25',    '0.5',     1,     '0.00' ],
		[ 'mod',  '7.5',     '2',       2,     '0.00' ],

		[ 'pow',  '2',       '15',      0,     '32768' ],
		[ 'pow',  '1.5',     '2',       0,     '2.2' ],
		[ 'pow',  '1.5',     '2',       1,     '2.2' ],
		[ 'pow',  '1.5',     '2',       10,    '2.25' ],
		[ 'pow',  '1.5',     '3',       0,     '3.3' ],
		[ 'pow',  '-1.5',    '2',       0,     '2.2' ],
		[ 'pow',  '-2',      '3',       0,     '-8' ],
		[ 'pow',  '2',       '2.0',     0,     '4' ],
		[ 'pow',  '0',       '0',       0,     '1' ],
		[ 'pow',  '5',       '0',       0,     '1' ],
		[ 'pow',  '2',       '-1',      0,     '0' ],
		[ 'pow',  '2',       '-1',      3,     '0.500' ],
		[ 'pow',  '1.5',     '-2',      3,     '0.444' ],
		[ 'pow',  '-2',      '-1',      5,     '-0.50000' ],
		[ 'pow',  '2',       '100',     0,     '1267650600228229401496703205376' ],
		[ 'pow',  '1.1',     '20',      0,     '6.7' ],
		[ 'pow',  '1.1',     '20',      40,    '6.72749994932560009201' ],
		[ 'pow',  '3.14159', '5',       3,     '306.01839' ],
		[ 'pow',  '2',       '-100',    30,    '0.' . ( '0' x 30 ) ],

		[ 'sqrt', '16',      undef,     0,     '4' ],
		[ 'sqrt', '2',       undef,     0,     '1' ],
		[ 'sqrt', '2',       undef,     5,     '1.41421' ],
		[ 'sqrt', '2.0000',  undef,     0,     '1.4142' ],
		[ 'sqrt', '0',       undef,     0,     '0' ],
		[ 'sqrt', '1.44',    undef,     0,     '1.20' ],
		[ 'sqrt', '0.25',    undef,     4,     '0.5000' ],
		);

	foreach my $tuple ( @tuples ) {
		my( $method, $a, $b, $scale, $expected ) = @$tuple;
		my $label = defined $b
			? "scale=$scale; ($a) $method ($b)"
			: "scale=$scale; $method($a)";

		my $x = $class->from_string($a);
		my @args = defined $b ? ( $class->from_string($b), $scale ) : ( $scale );
		my $result = eval { $x->$method(@args) };
		is $@, '', "$label does not die";
		is( ( $result ? $result->as_string : undef ), $expected, "$label is $expected" );
		is $x->as_string, $class->from_string($a)->as_string, "$label leaves its operand alone";
		}
	};

subtest 'math errors' => sub {
	my @tuples = (
		# method  a     b                         scale  message
		[ 'div',  '5',  '0',                      0,     'divide by 0' ],
		[ 'div',  '5',  '0.000',                  5,     'divide by 0' ],
		[ 'mod',  '5',  '0',                      0,     'divide by 0' ],
		[ 'pow',  '0',  '-1',                     0,     'divide by 0' ],
		[ 'pow',  '2',  '0.5',                    0,     'non-integer number' ],
		[ 'pow',  '2',  '99999999999999999999',   0,     'overflow: number cannot fit' ],
		[ 'pow',  '2',  '-99999999999999999999',  0,     'overflow: number cannot fit' ],
		[ 'sqrt', '-1', undef,                    0,     'negative number' ],
		);

	foreach my $tuple ( @tuples ) {
		my( $method, $a, $b, $scale, $message ) = @$tuple;
		my $label = defined $b ? "($a) $method ($b)" : "$method($a)";

		my @args = defined $b ? ( $class->from_string($b), $scale ) : ( $scale );
		my $result = eval { $class->from_string($a)->$method(@args) };
		my $error = $@;

		is $result, undef, "$label has no result";
		isa_ok $error, 'PerlPowerTools::bc::Error', "$label error";
		next unless ref $error;
		is $error->kind,    'math',   "$label is a math error";
		is $error->status,  1,        "$label has status 1";
		is $error->message, $message, "$label message";
		}
	};

done_testing();
