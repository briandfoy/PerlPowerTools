use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';
require './t/bc-experiment/lib/harness.pl';

# Expressions, variables, ibase/obase/scale, and the errors they make.
# Each case runs a bc program from standard input. The expected
# results come from /usr/bin/bc (Gavin D. Howard's bc 6.7.6). To check
# this table against a real bc instead of bin/bc-experiment, set
# BC_REFERENCE to that program:
#
#	BC_REFERENCE=/usr/bin/bc prove t/bc-experiment/expr.t

delete $ENV{BC_DEBUG};
delete $ENV{BC_LINE_LENGTH};

my $program = 'bin/bc-experiment';

sanity_test($program);

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	};

# When standard output and standard error are the same file, bc
# breaks this message after "ibase" with a backslash. These tests
# capture them separately, as the regression tests do.
my $bad_assignment = 'bad assignment: left side must be scale, ibase, obase, seed, last, var, or array element';
my $wrong_type     = 'variable or array element is the wrong type';

my @tables = (
	[ 'arithmetic',
		[ '1 + 2',            "3\n" ],
		[ '5 - 3',            "2\n" ],
		[ '3 - 5',            "-2\n" ],
		[ '4 * 3',            "12\n" ],
		[ '10 / 4',           "2\n" ],
		[ '10 % 3',           "1\n" ],
		[ '2 ^ 10',           "1024\n" ],
		[ '-5',               "-5\n" ],
		[ '-1',               "-1\n" ],
		[ '15%3',             "0\n" ],
		[ '29%5',             "4\n" ],
		[ '2^15',             "32768\n" ],
		[ '1.5 + 2.25',       "3.75\n" ],
		[ '1.0 / 3',          "0\n" ],
		[ '7.5 % 2',          "1.5\n" ],
		[ '1.5 * 1.5',        "2.2\n" ],
		[ '2 ^ -1',           "0\n" ],
		[ 'scale = 5; 1/3',   ".33333\n" ],
		],

	[ 'precedence',
		[ '1 + 2 * 3',        "7\n" ],
		[ '(1 + 2) * 3',      "9\n" ],
		[ '3*2+5',            "11\n" ],
		[ '3*(2+5)',          "21\n" ],
		[ '2 ^ 3 ^ 2',        "512\n" ],
		[ '10 - 4 - 3',       "3\n" ],
		[ '-2 ^ 2',           "4\n" ],
		[ '- -5',             "5\n" ],
		[ '-(-5)',            "5\n" ],
		[ '!2^2',             "0\n" ],
		[ '4+5*2^3',          "44\n" ],
		[ '-(4+5)+8',         "-1\n" ],
		[ '1 < 2 < 3',        "1\n" ],
		[ '2 + 3 > 4',        "1\n" ],
		[ "v = 3 < 5\nv",     "1\n3\n" ],
		[ "v = (3 < 5)\nv",   "1\n" ],
		[ "v = 4+5*2^3\nv",   "44\n" ],
		],

	[ 'relational and boolean',
		[ '!0',               "1\n" ],
		[ '!5',               "0\n" ],
		[ '1 && 1',           "1\n" ],
		[ '1 && 0',           "0\n" ],
		[ '0 || 2',           "1\n" ],
		[ '0 || 0',           "0\n" ],
		[ '3 == 3',           "1\n" ],
		[ '3 != 3',           "0\n" ],
		[ '2 < 3',            "1\n" ],
		[ '2 <= 2',           "1\n" ],
		[ '3 > 4',            "0\n" ],
		[ '3 >= 4',           "0\n" ],
		[ '1.50 == 1.5',      "1\n" ],
		],

	[ 'variables and assignment',
		[ 'x',                         "0\n" ],
		[ 'x = 3',                     "" ],
		[ '(x = 3)',                   "3\n" ],
		[ '(x) = 2',                   "2\n" ],
		[ 'x = 2.5; x',                "2.5\n" ],
		[ 'var=12;var',                "12\n" ],
		[ 'a = b = 4; a; b',           "4\n4\n" ],
		[ 'abc_1 = 5; abc_1',          "5\n" ],
		[ 'x_ = 1; x_',                "1\n" ],
		[ 'x = 3; x++; x',             "3\n4\n" ],
		[ 'x = 3; ++x',                "4\n" ],
		[ 'x = 5; x--; x',             "5\n4\n" ],
		[ 'x = 5; --x',                "4\n" ],
		[ 'x+++y',                     "0\n" ],
		[ 'x=2; x+=3; x',              "5\n" ],
		[ 'x=5; x-=3; x',              "2\n" ],
		[ 'x = 3; x *= 4; x',          "12\n" ],
		[ 'x = 16; x /= 4; x',         "4\n" ],
		[ 'x = 16; x /= 0.5; x',       "32\n" ],
		[ 'x = 56; x %= 17; x',        "5\n" ],
		[ 'x = 5; x ^= 4; x',          "625\n" ],
		[ 'x = 5; x ^= 0; x',          "1\n" ],
		[ 'x = 5; x ^= -1; x',         "0\n" ],
		[ 'x = 5; y = 2; x ^= y; x',   "25\n" ],
		],

	[ 'scale, ibase, and obase',
		[ 'scale',                          "0\n" ],
		[ 'ibase',                          "10\n" ],
		[ 'obase',                          "10\n" ],
		[ 'scale=2.7; scale',               "2\n" ],
		[ '(scale=2.7)',                    "2.7\n" ],
		[ 'scale++; scale',                 "0\n1\n" ],
		[ 'scale=3; ++scale',               "4\n" ],
		[ 'ibase=16; FF; A; Z; 10; F.8',    "255\n10\n35\n16\n15.5\n" ],
		[ 'ibase=2; 101; 0.1; .11; 12; A',  "5\n.5\n.75\n4\n10\n" ],
		[ 'ibase=16; ibase=A; ibase',       "10\n" ],
		[ 'ibase += 6; ibase',              "16\n" ],
		[ '(ibase=16)',                     "16\n" ],
		[ 'ibase=16; obase=10; obase',      "10\n" ],
		[ 'obase=16; 255; 255.5; -10.75',   "FF\nFF.8\n-A.C0\n" ],
		[ 'obase=2; 5; .5',                 "101\n.1000\n" ],
		[ 'obase=100; 12345',               " 01 23 45\n" ],
		[ 'obase=1000000000; obase',        " 000000001 000000000\n" ],
		],

	[ 'last and .',
		[ 'last',                                      "0\n" ],
		[ '.',                                         "0\n" ],
		[ '5; last',                                   "5\n5\n" ],
		[ '5; .',                                      "5\n5\n" ],
		[ '5; . + 1',                                  "5\n6\n" ],
		[ '5; last * 2; last',                         "5\n10\n10\n" ],
		[ 'x = 7; last',                               "0\n" ],
		[ '(x = 7); last',                             "7\n7\n" ],
		[ 'print 9; last',                             "99\n" ],
		[ 'print "a"; last',                           "a0\n" ],
		[ 'print 3, 4; last',                          "344\n" ],
		[ '5; last = 2; last',                         "5\n2\n" ],
		[ '5; . = 3; .',                               "5\n3\n" ],
		[ 'last++; last',                              "0\n0\n" ],
		[ '5; ++.',                                    "5\n6\n" ],
		[ '5; .++',                                    "5\n5\n" ],
		[ 'scale = 3; 1/3; scale(last)',               ".333\n3\n" ],
		[ 'obase = 16; 255; obase = 10; last',         "FF\n255\n" ],
		[ 'define f() { return last }; 4; f()',        "4\n4\n" ],
		[ 'define f() { 8 }; f(); last',               "8\n0\n0\n" ],
		[ '3; for (i = 0; i < 3; i++) .; last',        "3\n3\n3\n3\n3\n" ],
		[ 'a = .; a',                                  "0\n" ],
		[ 'x[.] = 2; 4; x[4]',                         "4\n0\n" ],
		[ 'sqrt(16); last',                            "4\n4\n" ],
		[ '5; .5',                                     "5\n.5\n" ],
		[ '5;..',                                      "5\n", parse_error('bad expression'), 2 ],
		[ '5; . 5',                                    "5\n", parse_error('bad expression'), 2 ],
		[ '5; .a',                                     "5\n", parse_error('bad expression'), 2 ],
		[ 'last()',                                    '', parse_error('bad expression'), 2 ],
		[ 'define last() { return 1 }',                '', parse_error('bad function definition'), 2 ],
		],

	[ 'built-ins',
		[ 'sqrt(16)',               "4\n" ],
		[ 'sqrt(2)',                "1\n" ],
		[ 'scale=5; sqrt(2)',       "1.41421\n" ],
		[ 'sqrt(2)+sqrt(2)',        "2\n" ],
		[ 'length(123.45)',         "5\n" ],
		[ 'length(0.000)',          "3\n" ],
		[ 'length(sqrt(2))',        "1\n" ],
		[ 'scale(1.234)',           "3\n" ],
		[ 'scale(-1.50)',           "2\n" ],
		[ 'scale(x)',               "0\n" ],
		[ 'scale(sqrt(2))',         "0\n" ],
		],

	[ 'numbers and lines',
		[ 'Z',                  "35\n" ],
		[ 'ZZ',                 "385\n" ],
		[ 'X',                  "33\n" ],
		[ '12.',                "12\n" ],
		[ '.5',                 ".5\n" ],
		[ "12\\\n34",           "1234\n" ],
		[ "1 \\\n+ 2",          "3\n" ],
		[ ';;;1;;',             "1\n" ],
		[ '1;',                 "1\n" ],
		[ 'x; y',               "0\n0\n" ],
		[ "1\n2",               "1\n2\n" ],
		[ '',                   "" ],
		],

	[ 'parse errors',
		[ '1 + + 2',              '', parse_error('bad expression'), 2 ],
		[ '1 +',                  '', parse_error('bad expression'), 2 ],
		[ '(1 + 2',               '', parse_error('bad expression'), 2 ],
		[ '1 + (2',               '', parse_error('bad expression'), 2 ],
		[ '1 2',                  '', parse_error('bad expression'), 2 ],
		[ '4 5 +',                '', parse_error('bad expression'), 2 ],
		[ '1 )',                  '', parse_error('bad expression'), 2 ],
		[ '(1))',                 '', parse_error('bad expression'), 2 ],
		[ 'x =',                  '', parse_error('bad expression'), 2 ],
		[ 'x = (1',               '', parse_error('bad expression'), 2 ],
		[ '!',                    '', parse_error('bad expression'), 2 ],
		[ '1 == == 2',            '', parse_error('bad expression'), 2 ],
		[ 'x++ 5',                '', parse_error('bad expression'), 2 ],
		[ 'Abc',                  '', parse_error('bad expression'), 2 ],
		[ 'x Y',                  '', parse_error('bad expression'), 2 ],
		[ '1.2.3',                '', parse_error('bad expression'), 2 ],
		[ 'this is not bc yet',   '', parse_error('bad expression'), 2 ],
		[ 'sqrt(1,2)',            '', parse_error('bad expression'), 2 ],
		[ '--5',                  '', parse_error('bad token'), 2 ],
		[ '++5',                  '', parse_error('bad token'), 2 ],
		[ '5++',                  '', parse_error('bad token'), 2 ],
		[ '++(x)',                '', parse_error('bad token'), 2 ],
		[ ')',                    '', parse_error('bad token'), 2 ],
		[ '* 2',                  '', parse_error('bad token'), 2 ],
		[ '+ 2',                  '', parse_error('bad token'), 2 ],
		[ '= 2',                  '', parse_error('bad token'), 2 ],
		[ '== 2',                 '', parse_error('bad token'), 2 ],
		[ 'sqrt 2',               '', parse_error('bad token'), 2 ],
		[ 'sqrt(1',               '', parse_error('bad token', 2), 2 ],
		[ 'sqrt(1 + 2',           '', parse_error('bad token', 2), 2 ],
		[ "sqrt(1\n)",            '', parse_error('bad token', 2), 2 ],
		[ "length(12\n3)",        '', parse_error('bad token', 2), 2 ],
		[ "sqrt(\n4)",            '', parse_error('bad expression', 2), 2 ],
		[ "(1\n)",                '', parse_error('bad expression'), 2 ],
		[ '()',                   '', parse_error('empty expression'), 2 ],
		[ 'sqrt()',               '', parse_error('empty expression'), 2 ],
		[ 'length()',             '', parse_error('empty expression'), 2 ],
		[ '1 = 2',                '', parse_error($bad_assignment), 2 ],
		[ '3 =< 4',               '', parse_error($bad_assignment), 2 ],
		[ '(x)++',                '', parse_error($bad_assignment), 2 ],
		[ 'x++ ++',               '', parse_error($bad_assignment), 2 ],
		[ '1 ~ 2',                '', parse_error(q(bad character '~')), 2 ],
		[ '1 & 2',                '', parse_error(q(bad character '&')), 2 ],
		[ '1 | 2',                '', parse_error(q(bad character '|')), 2 ],
		[ '_x',                   '', parse_error(q(bad character '_')), 2 ],
		[ "1\n1+\n2",             "1\n", parse_error('bad expression', 2), 2 ],
		[ '1; 1+',                "1\n", parse_error('bad expression'), 2 ],
		],

	[ 'math and runtime errors',
		[ '1 / 0',                        '', math_error('divide by 0'), 1 ],
		[ '1 % 0',                        '', math_error('divide by 0'), 1 ],
		[ '2 ^ 1.5',                      '', math_error('non-integer number'), 1 ],
		[ 'sqrt(-4)',                     '', math_error('negative number'), 1 ],
		[ '1; 2/0; 3',                    "1\n", math_error('divide by 0'), 1 ],
		[ "1\n2/0\n3",                    "1\n", math_error('divide by 0'), 1 ],
		[ 'x = 1; x /= 0; x',             '', math_error('divide by 0'), 1 ],
		[ 'scale=-1',                     '', math_error('negative number'), 1 ],
		[ 'scale=-0.5',                   '', math_error('negative number'), 1 ],
		[ '--scale',                      '', math_error('negative number'), 1 ],
		[ 'obase=-1',                     '', math_error('negative number'), 1 ],
		[ 'scale=99999999999999999999999', '', math_error('overflow: number cannot fit'), 1 ],
		[ 'ibase=1',                      '', runtime_error('bad ibase: must be [2, 36]'), 3 ],
		[ 'ibase=37',                     '', runtime_error('bad ibase: must be [2, 36]'), 3 ],
		[ 'obase=1000000001',             '', runtime_error('bad obase: must be [0, 1000000000]'), 3 ],
		[ '1 + x = 3',                    '', runtime_error($wrong_type), 3 ],
		[ '2 * x = 3',                    '', runtime_error($wrong_type), 3 ],
		[ '-x = 3',                       '', runtime_error($wrong_type), 3 ],
		],

	[ 'abs() and the functions with no arguments',
		[ 'abs(-3.50)',                  "3.50\n" ],
		[ 'abs(3)',                      "3\n" ],
		[ 'abs(-0.000)',                 "0\n" ],
		[ 'x = -2; abs(x)',              "2\n" ],
		[ 'scale(abs(-1.230))',          "3\n" ],
		[ '-abs(-2)',                    "-2\n" ],
		[ 'a = abs(-2)^2; a',            "4\n" ],
		[ 'print abs(-2), "\n"',         "2\n" ],
		[ 'maxibase()',                  "36\n" ],
		[ 'maxobase()',                  "1000000000\n" ],
		[ 'maxscale()',                  "18446744073709551614\n" ],
		[ 'maxibase() + 1',              "37\n" ],
		[ 'line_length()',               "69\n" ],
		[ 'global_stacks()',             "0\n" ],
		[ 'leading_zero()',              "0\n" ],
		[ 'abs()',                       '', parse_error('empty expression'), 2 ],
		[ 'abs(1, 2)',                   '', parse_error('bad expression'), 2 ],
		[ 'abs',                         '', parse_error('bad token'), 2 ],
		[ 'abs = 1',                     '', parse_error('bad token'), 2 ],
		[ 'abs[0] = 1',                  '', parse_error('bad token'), 2 ],
		[ 'abs(-3)++',                   '', parse_error($bad_assignment), 2 ],
		[ '++abs(-3)',                   '', parse_error('bad token'), 2 ],
		[ "abs(-3\n",                    '', parse_error( 'bad token', 2 ), 2 ],
		[ 'define abs(x) { return 1 }',  '', parse_error('bad function definition'), 2 ],
		[ 'maxibase',                    '', parse_error('bad token'), 2 ],
		[ 'maxibase(1)',                 '', parse_error('bad token'), 2 ],
		[ 'maxibase(',                   '', parse_error('bad token'), 2 ],
		[ 'maxibase = 1',                '', parse_error('bad token'), 2 ],
		[ 'maxibase()++',                '', parse_error($bad_assignment), 2 ],
		[ 'define maxibase() { return 1 }', '', parse_error('bad function definition'), 2 ],
		],
	);

run_tables( @tables );

subtest 'functions that report options' => sub {
	my @cases = (
		[ [ '-L' ], {},                          'line_length()',   "0\n" ],
		[ [],       { BC_LINE_LENGTH => 0 },     'line_length()',   "0\n" ],
		[ [],       { BC_LINE_LENGTH => 1 },     'line_length()',   "69\n" ],
		[ [],       { BC_LINE_LENGTH => 3 },     'line_length()',   "2\n" ],
		[ [],       { BC_LINE_LENGTH => 40 },    'line_length()',   "39\n" ],
		[ [],       { BC_LINE_LENGTH => 65536 }, 'line_length()',   "69\n" ],
		[ [ '-g' ], {},                          'global_stacks()', "1\n" ],
		[ [ '-z' ], {},                          'leading_zero()',  "1\n" ],
		);
	foreach my $case ( @cases ) {
		my( $args, $env, $input, $output ) = @$case;
		local @ENV{ keys %$env } = values %$env;
		check_bc( "$input\n", $args, $output );
		}
	};

subtest 'interactive mode keeps going after errors' => sub {
	check_bc( "1/0\n5\n", [ '-i' ], "5\n", math_error('divide by 0'), 0 );
	check_bc( "1 2\n5\n", [ '-i' ], "5\n", parse_error('bad expression'), 0 );
	};

# read() reads a line from standard input and evaluates it as one
# expression. Here the program is in -e and the line is on standard
# input, except in the last few cases, where the program and the
# lines that read() reads share standard input.
subtest 'read()' => sub {
	my @cases = (
		# program                               stdin              output
		[ 'read()',                             "5\n",             "5\n" ],
		[ 'x = read(); x * 2',                  "21\n",            "42\n" ],
		[ 'read() + read()',                    "1\n2\n",          "3\n" ],
		[ 'read()',                             "2 + 3\n",         "5\n" ],
		[ 'read()',                             "x = 4\n",         "4\n" ],
		[ 'read()',                             "sqrt(16)\n",      "4\n" ],
		[ 'read()',                             "-5\n",            "-5\n" ],
		[ 'read()',                             "  7  \n",         "7\n" ],
		[ 'read()',                             "5 # c\n",         "5\n" ],
		[ 'read()',                             "/* c */ 6\n",     "6\n" ],
		[ 'ibase=16; read()',                   "FF\n",            "255\n" ],
		[ 'scale=2; read()',                    "1/3\n",           ".33\n" ],
		[ 'define f() { return read() }; f()',  "7\n",             "7\n" ],
		);
	foreach my $case ( @cases ) {
		my( $program, $stdin, $output ) = @$case;
		check_bc( $stdin, [ '-e', $program ], $output );
		}

	my $nested = "\nRuntime error: read() call inside of a read() call\n    <stdin>:1\n\n";
	my $in_read = "\nMath error: divide by 0\n    0: (read)\n    1: (main)\n\n";
	my @errors = (
		# program     stdin          error                                         return
		[ 'read()',   "1 2\n",       parse_error('bad expression'),                2 ],
		[ 'read()',   "\n",          parse_error('bad expression'),                2 ],
		[ 'read()',   "quit\n",      parse_error('bad expression'),                2 ],
		[ 'read()',   '',            runtime_error('bad read() expression'),       3 ],
		[ 'read()',   "1;2\n",       runtime_error('bad read() expression'),       3 ],
		[ 'read()',   "read()\n5\n", $nested,                                      3 ],
		[ 'read()',   "1/0\n",       $in_read,                                     1 ],
		[ 'read',     "5\n",         parse_error( 'bad token', 1, '<exprs>' ),     2 ],
		[ 'read(1)',  "5\n",         parse_error( 'bad token', 1, '<exprs>' ),     2 ],
		[ 'x = read', "5\n",         parse_error( 'bad token', 1, '<exprs>' ),     2 ],
		);
	foreach my $case ( @errors ) {
		my( $program, $stdin, $error, $rc ) = @$case;
		check_bc( $stdin, [ '-e', $program ], '', $error, $rc );
		}

	check_bc( "x = read()\n5\nx\n",          [], "5\n" );
	check_bc( "read() + read()\n3\n4\n7\n",  [], "7\n7\n" );
	check_bc( "read()\n1 2\n9\n",            [], '', parse_error('bad expression'), 2 );
	check_bc( "read()\n1/0\n8\n",            [ '-i' ], "8\n", $in_read, 0 );
	check_bc( "read()\n1 2\n8\n",            [ '-i' ], "8\n", parse_error('bad expression'), 0 );
	};

subtest 'locations in -e expressions' => sub {
	check_bc( '', [ '-e', '1', '-e', '2+' ], "1\n",
		parse_error( 'bad expression', 2, '<exprs>' ), 2 );
	};

done_testing();
