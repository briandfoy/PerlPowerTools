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
		[ 'x = 56; x %= 0.5; x',       "0\n" ],
		[ 'x = 56; x %= 1.9; x',       ".9\n" ],
		[ 'x = 56; x %= -2; x',        "0\n" ],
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
		[ '++x(1)',               '', parse_error('bad token'), 2 ],
		[ '--x()',                '', parse_error('bad token'), 2 ],
		[ '++x (',                '', parse_error('bad token'), 2 ],
		[ '++scale(1)',           '', parse_error('bad token'), 2 ],
		[ 'define f() { return 1 }; ++f()', '', parse_error('bad token'), 2 ],
		[ '++ibase(',             '', parse_error('bad expression'), 2 ],
		[ '++x[1](2)',            '', parse_error('bad expression'), 2 ],
		[ 'x++(1)',               '', parse_error('bad expression'), 2 ],
		[ '++x 1',                '', parse_error('bad expression'), 2 ],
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
		[ 'x = 56; x %= 0; x',            '', math_error('divide by 0'), 1 ],
		[ 'x = 5; x ^= 0.5; x',           '', math_error('non-integer number'), 1 ],
		[ 'x = -1; y = 0.5; x ^= y; x',   '', math_error('non-integer number'), 1 ],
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

	# An assignment operator where an operand belongs is a bad
	# assignment, except at the start of a statement. Parentheses can
	# be assigned to only if what is inside them ends in a name or ],
	# and that waits until the assignment runs to fail.
	[ 'assignment targets',
		[ 'x + = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x - = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x * = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x / = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x % = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x ^ = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x @ = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x << = 2',                    '', parse_error($bad_assignment), 2 ],
		[ 'x >> = 2',                    '', parse_error($bad_assignment), 2 ],
		[ 'x == = 2',                    '', parse_error($bad_assignment), 2 ],
		[ 'x != = 2',                    '', parse_error($bad_assignment), 2 ],
		[ 'x < = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x <= = 2',                    '', parse_error($bad_assignment), 2 ],
		[ 'x > = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x >= = 2',                    '', parse_error($bad_assignment), 2 ],
		[ 'x && = 2',                    '', parse_error($bad_assignment), 2 ],
		[ 'x || = 2',                    '', parse_error($bad_assignment), 2 ],
		[ '1 + = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x + += 2',                    '', parse_error($bad_assignment), 2 ],
		[ 'x + <<= 2',                   '', parse_error($bad_assignment), 2 ],
		[ 'x = = 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x += = 2',                    '', parse_error($bad_assignment), 2 ],
		[ 'x = 1 + = 2',                 '', parse_error($bad_assignment), 2 ],
		[ 'x - - = 2',                   '', parse_error($bad_assignment), 2 ],
		[ 'x + =',                       '', parse_error($bad_assignment), 2 ],
		[ '- = 2',                       '', parse_error($bad_assignment), 2 ],
		[ '! = 2',                       '', parse_error($bad_assignment), 2 ],
		[ '(= 2)',                       '', parse_error($bad_assignment), 2 ],
		[ 'x + (= 2)',                   '', parse_error($bad_assignment), 2 ],
		[ 'print = 2',                   '', parse_error($bad_assignment), 2 ],
		[ 'if (= 2) 1',                  '', parse_error($bad_assignment), 2 ],
		[ '5; x + = 2',                  "5\n", parse_error($bad_assignment), 2 ],
		[ '= 2',                         '', parse_error('bad token'), 2 ],
		[ '+= 2',                        '', parse_error('bad token'), 2 ],
		[ '-- = 2',                      '', parse_error('bad token'), 2 ],
		[ 'x - - 2',                     "2\n" ],
		[ '(x) = 2; x',                  "2\n2\n" ],
		[ '((x)) = 2; x',                "2\n2\n" ],
		[ '(a[0]) = 2; a[0]',            "2\n2\n" ],
		[ '(scale) = 2; scale',          "2\n2\n" ],
		[ '(last) = 2; last',            "2\n2\n" ],
		[ '(.) = 2; .',                  "2\n2\n" ],
		[ '(x) += 2; x',                 "2\n2\n" ],
		[ '(x) = (y) = 3; x; y',         "3\n3\n3\n" ],
		[ '(1) = 2',                     '', parse_error($bad_assignment), 2 ],
		[ '((1)) = 2',                   '', parse_error($bad_assignment), 2 ],
		[ '(x+1) = 2',                   '', parse_error($bad_assignment), 2 ],
		[ '((x)+1) = 2',                 '', parse_error($bad_assignment), 2 ],
		[ '(x++) = 2',                   '', parse_error($bad_assignment), 2 ],
		[ '(x = 1) = 2',                 '', parse_error($bad_assignment), 2 ],
		[ '(scale(1)) = 2',              '', parse_error($bad_assignment), 2 ],
		[ '(sqrt(x)) = 2',               '', parse_error($bad_assignment), 2 ],
		[ '(abs(x)) = 2',                '', parse_error($bad_assignment), 2 ],
		[ '(maxibase()) = 2',            '', parse_error($bad_assignment), 2 ],
		[ '(1) += 2',                    '', parse_error($bad_assignment), 2 ],
		[ '(1)$ = 2',                    '', parse_error($bad_assignment), 2 ],
		[ '(x + 1)$ = 2',                '', parse_error($bad_assignment), 2 ],
		[ '(x$) = 2',                    '', runtime_error($wrong_type), 3 ],
		[ '(++x) = 2',                   '', runtime_error($wrong_type), 3 ],
		[ '(-x) = 2',                    '', runtime_error($wrong_type), 3 ],
		[ '(1+x) = 2',                   '', runtime_error($wrong_type), 3 ],
		[ '1 + (x) = 2',                 '', runtime_error($wrong_type), 3 ],
		[ '-(x) = 2',                    '', runtime_error($wrong_type), 3 ],
		[ '(x)$ = 2',                    '', runtime_error($wrong_type), 3 ],
		],

	[ 'truncation ($)',
		[ '3.789$',                      "3\n" ],
		[ '-3.789$',                     "-3\n" ],
		[ '-0.5$',                       "0\n" ],
		[ 'x = 2.5; x$',                 "2\n" ],
		[ '(1/3)$',                      "0\n" ],
		[ '3$$',                         "3\n" ],
		[ '3.7$ + 1',                    "4\n" ],
		[ '2^1.5$',                      "2\n" ],
		[ '2.75$^2',                     "4\n" ],
		[ 'x++$',                        "0\n" ],
		[ 'x = 3; ++x$',                 "4\n" ],
		[ 'x = 1.5; -x$',                "-1\n" ],
		[ '!0.5$',                       "1\n" ],
		[ '!1.5$',                       "0\n" ],
		[ 'a[0] = 2.5; a[0]$',           "2\n" ],
		[ 'x = 2.5$; x',                 "2\n" ],
		[ '$',                           '', parse_error('bad token'), 2 ],
		[ '1 $ 2',                       '', parse_error('bad expression'), 2 ],
		[ 'x$++',                        '', parse_error($bad_assignment), 2 ],
		[ '1.5$ ++',                     '', parse_error('bad token'), 2 ],
		[ '1$ = 1',                      '', parse_error($bad_assignment), 2 ],
		[ 'x$ = 1',                      '', runtime_error($wrong_type), 3 ],
		[ 'x$$ = 1',                     '', runtime_error($wrong_type), 3 ],
		[ 'a[0]$ = 1',                   '', runtime_error($wrong_type), 3 ],
		[ '(x)$ = 1',                    '', runtime_error($wrong_type), 3 ],
		[ 'x$ += 1',                     '', runtime_error($wrong_type), 3 ],
		],

	[ 'precision (@)',
		[ '1.23456@2',                   "1.23\n" ],
		[ '1.2@5',                       "1.20000\n" ],
		[ '-1.23456@2',                  "-1.23\n" ],
		[ '-1.25@1',                     "-1.2\n" ],
		[ '1.23456@0',                   "1\n" ],
		[ '0.0001@2',                    "0\n" ],
		[ '1@2.0',                       "1.00\n" ],
		[ '2@3@1',                       "2.000\n" ],
		[ '3.14159 @ 2 @ 0',             "3.14\n" ],
		[ '2@1^2',                       "4.0\n" ],
		[ '2^3@1',                       "8\n" ],
		[ '2@1^-1',                      "0\n" ],
		[ '10@2*3',                      "30.00\n" ],
		[ '1.2345 @ 2 + 1',              "2.23\n" ],
		[ '!0.5@0',                      "0\n" ],
		[ '1.5$@2',                      "1.00\n" ],
		[ '1@2$',                        "1.00\n" ],
		[ '1.5 @ 0 == 1',                "1\n" ],
		[ 'x = 1.5; x @= 3; x',          "1.500\n" ],
		[ 'x = 1.25; x @= 1; x',         "1.2\n" ],
		[ 'a[1] @= 2; a[1]',             "0\n" ],
		[ '1.5@1.5',                     '', math_error('non-integer number'), 1 ],
		[ '1.5@-1',                      '', math_error('negative number'), 1 ],
		[ '1@-1.5',                      '', math_error('non-integer number'), 1 ],
		[ 'x = 2; x @= 1.5',             '', math_error('non-integer number'), 1 ],
		[ '1@99999999999999999999999',   '', math_error('overflow: number cannot fit'), 1 ],
		[ '1 @',                         '', parse_error('bad expression'), 2 ],
		[ '@ 1',                         '', parse_error('bad token'), 2 ],
		],

	[ 'shifts (<< and >>)',
		[ '1.5 << 2',                    "150\n" ],
		[ '1.5 << 0',                    "1.5\n" ],
		[ '1.000 << 1',                  "10.00\n" ],
		[ '0.001 << 5',                  "100\n" ],
		[ '-1.5 << 1',                   "-15\n" ],
		[ '0 << 5',                      "0\n" ],
		[ '1.5 >> 2',                    ".015\n" ],
		[ '150 >> 2',                    "1.50\n" ],
		[ '1.000 >> 1',                  ".1000\n" ],
		[ '-1 >> 1',                     "-.1\n" ],
		[ '0 >> 5',                      "0\n" ],
		[ '123.456 >> 10',               ".0000000123456\n" ],
		[ 'scale = 5; 1 >> 2',           ".01\n" ],
		[ '1+1 << 2',                    "200\n" ],
		[ '1 << 2 + 1',                  "1000\n" ],
		[ '3 << 1 * 2',                  "300\n" ],
		[ '2 ^ 2 << 1',                  "40\n" ],
		[ '1 << 2 << 1',                 "1000\n" ],
		[ '8 >> 1 >> 1',                 ".08\n" ],
		[ '1 << 2 < 5',                  "0\n" ],
		[ '1 << 1 == 10',                "1\n" ],
		[ '1 << 1 && 1',                 "1\n" ],
		[ 'x = 1 << 2; x',               "100\n" ],
		[ 'x = 1; x <<= 3; x',           "1000\n" ],
		[ 'x = 1000; x >>= 2; x',        "10.00\n" ],
		[ 'x = 3; x <<= 1 + 1; x',       "300\n" ],
		[ 'x = 3; y = x <<= 1; y',       "30\n" ],
		[ 'scale = 2; scale <<= 1; scale', "20\n" ],
		[ '1 << 1.5',                    '', math_error('non-integer number'), 1 ],
		[ '1 << -1',                     '', math_error('negative number'), 1 ],
		[ '1 >> 1.5',                    '', math_error('non-integer number'), 1 ],
		[ '1 >> -1',                     '', math_error('negative number'), 1 ],
		[ 'x <<= 1.5',                   '', math_error('non-integer number'), 1 ],
		[ '1 << 99999999999999999999999', '', math_error('overflow: number cannot fit'), 1 ],
		[ '1 <<',                        '', parse_error('bad expression'), 2 ],
		[ '<< 1',                        '', parse_error('bad token'), 2 ],
		[ '1 < < 2',                     '', parse_error('bad expression'), 2 ],
		[ '1 <<= 2',                     '', parse_error($bad_assignment), 2 ],
		[ '1 >>= 2',                     '', parse_error($bad_assignment), 2 ],
		[ 'x <<= 1 <<= 1',               '', parse_error($bad_assignment), 2 ],
		[ 'x = 1 << 1 = 2',              '', parse_error($bad_assignment), 2 ],
		[ 'x$ <<= 1',                    '', runtime_error($wrong_type), 3 ],
		],

	# NeX is N with its radix point moved X places, like N << X or
	# N >> -X. Both N and X are read in ibase, and X has to be an
	# integer right after the e or e-.
	[ 'scientific notation input',
		[ '1e2; 1.89237e9; 4.2890e-3',            "100\n1892370000\n.0042890\n" ],
		[ 'scale(4.2890e-3); scale(1.000e2); scale(1e2); scale(12.5e-1)', "7\n1\n0\n2\n" ],
		[ '1e0; 1e-0; 0e5; 0.00e2',               "1\n1\n0\n0\n" ],
		[ '5e-1; 1.5e1; 1.25e1; 12e-1; 99e-2',    ".5\n15\n12.5\n1.2\n.99\n" ],
		[ '1.e2; .5e1; 1.000e2',                  "100\n5\n100.0\n" ],
		[ '1e-20; scale(1e-20)',                  ".00000000000000000001\n20\n" ],
		[ '-1e2; 1e2 + 1; 2 * 1e1',               "-100\n101\n20\n" ],
		[ 'x = 1e2; x; a[1e1] = 5; a[10]',        "100\n5\n" ],
		[ '1eA; 1e1A',                            "10000000000\n100000000000000000000\n" ],
		[ '1eZ',                                  "100000000000000000000000000000000000\n" ],
		[ '1E2',                                  "242\n" ],
		[ 'ibase = 16; FFeA',                     "2550000000000\n" ],
		[ 'ibase = 16; 10e-4',                    ".0016\n" ],
		[ 'ibase = 16; 1e10',                     "10000000000000000\n" ],
		[ 'ibase = 2; 1e11; 1e-10',               "1000\n.01\n" ],
		[ '1e99999999999999999999',               '', math_error('overflow: number cannot fit'), 1 ],
		[ '1e+2',                                 '', parse_error(q(bad character '+')), 2 ],
		[ '1e 2',                                 '', parse_error(q(bad character ' ')), 2 ],
		[ '1e -2',                                '', parse_error(q(bad character ' ')), 2 ],
		[ '1e',                                   '', parse_error(qq(bad character '\n')), 2 ],
		[ '1e-',                                  '', parse_error(qq(bad character '\n')), 2 ],
		[ 'e = 5; 1e',                            '', parse_error(qq(bad character '\n')), 2 ],
		[ '1e2e3',                                '', parse_error('bad expression'), 2 ],
		[ '1e2.5',                                '', parse_error('bad expression'), 2 ],
		[ '1e-1.5',                               '', parse_error('bad expression'), 2 ],
		[ '1e-1e1',                               '', parse_error('bad expression'), 2 ],
		[ '1 e 2',                                '', parse_error('bad expression'), 2 ],
		],

	# modexp(a, b, c) is a^b % c for integers, with the sign of a^b.
	# For errors, bc checks for c = 0 first, then a negative b, and then
	# for fractions.
	[ 'modexp',
		[ 'modexp(2, 10, 1000)',                         "24\n" ],
		[ 'modexp(7, 222, 1000000007)',                  "286423514\n" ],
		[ 'modexp(3, 0, 7)',                             "1\n" ],
		[ 'modexp(0, 0, 7)',                             "1\n" ],
		[ 'modexp(0, 0, 1)',                             "1\n" ],
		[ 'modexp(-3, 0, 5)',                            "1\n" ],
		[ 'modexp(5, 3, 1)',                             "0\n" ],
		[ 'modexp(3, 1, 3)',                             "0\n" ],
		[ 'modexp(-2, 3, 5)',                            "-3\n" ],
		[ 'modexp(2, 3, -5)',                            "3\n" ],
		[ 'modexp(-2, 3, -5)',                           "-3\n" ],
		[ 'modexp(-3, 2, 4)',                            "1\n" ],
		[ 'modexp(-3, 3, 3)',                            "0\n" ],
		[ 'modexp(-0, 3, 5)',                            "0\n" ],
		[ 'modexp(3, 4, -1)',                            "0\n" ],
		[ 'modexp(-1, 99999999999999999999999, 7)',      "-1\n" ],
		[ 'modexp(2, 99999999999999999999999, 5)',       "3\n" ],
		[ 'modexp(99999999999999999999999, 2, 99999999999999999999998)', "1\n" ],
		[ 'modexp(2, 3, 99999999999999999999999)',       "8\n" ],
		[ 'modexp(2.0, 3, 5); modexp(2, 3.0, 5); modexp(2, 3, 5.0)', "3\n3\n3\n" ],
		[ 'scale = 3; modexp(10, 2, 7.000)',             "2\n" ],
		[ 'scale = 5; modexp(2, 10, 1000)',              "24\n" ],
		[ 'x = modexp(2, 3, 5); x',                      "3\n" ],
		[ 'modexp (2, 3, 5)',                            "3\n" ],
		[ 'modexp(2, 3, 0)',                             '', math_error('divide by 0'), 1 ],
		[ 'modexp(2.5, 3, 0)',                           '', math_error('divide by 0'), 1 ],
		[ 'modexp(2, -1.5, 0)',                          '', math_error('divide by 0'), 1 ],
		[ 'modexp(2, -1, 5)',                            '', math_error('negative number'), 1 ],
		[ 'modexp(2.5, -1, 5)',                          '', math_error('negative number'), 1 ],
		[ 'modexp(2, -1.5, 5)',                          '', math_error('negative number'), 1 ],
		[ 'modexp(2.5, 3, 5)',                           '', math_error('non-integer number'), 1 ],
		[ 'modexp(2, 3.5, 5)',                           '', math_error('non-integer number'), 1 ],
		[ 'modexp(2, 3, 5.5)',                           '', math_error('non-integer number'), 1 ],
		[ 'modexp(-2.5, 2, 5)',                          '', math_error('non-integer number'), 1 ],
		[ 'modexp(1/0, 2, 5)',                           '', math_error('divide by 0'), 1 ],
		[ 'modexp',                                      '', parse_error('bad token'), 2 ],
		[ 'modexp()',                                    '', parse_error('empty expression'), 2 ],
		[ 'modexp(2, 10)',                               '', parse_error('bad expression'), 2 ],
		[ 'modexp(2, 10, 1000, 1)',                      '', parse_error('bad expression'), 2 ],
		[ 'modexp(2, , 5)',                              '', parse_error('bad expression'), 2 ],
		[ 'modexp(, 3, 5)',                              '', parse_error('bad expression'), 2 ],
		[ 'modexp(2, 3, )',                              '', parse_error('bad expression'), 2 ],
		[ 'modexp(2; 3, 5)',                             '', parse_error('bad token'), 2 ],
		[ "modexp(2,\n3, 5)",                            '', parse_error( 'bad expression', 2 ), 2 ],
		[ "modexp(2\n, 3, 5)",                           '', parse_error( 'bad token', 2 ), 2 ],
		[ "modexp(2, 3, 5\n)",                           '', parse_error( 'bad token', 2 ), 2 ],
		[ 'modexp(2, 3, 5',                              '', parse_error( 'bad token', 2 ), 2 ],
		[ 'modexp(',                                     '', parse_error( 'bad expression', 2 ), 2 ],
		[ 'modexp(2, 3, 5)++',                           '', parse_error($bad_assignment), 2 ],
		],

	# divmod(a, b, r[]) is a / b, and puts a % b in r[0]
	[ 'divmod',
		[ 'divmod(17, 5, r[]); r[0]',                    "3\n2\n" ],
		[ 'divmod(17.5, 5, r[]); r[0]',                  "3\n2.5\n" ],
		[ 'divmod(-7.5, 2, r[]); r[0]',                  "-3\n-1.5\n" ],
		[ 'divmod(-0.5, 1, r[]); r[0]',                  "0\n-.5\n" ],
		[ 'divmod(-17, 5.0, r[]); r[0]',                 "-3\n-2.0\n" ],
		[ 'divmod(-17.0, -5, r[]); r[0]',                "3\n-2.0\n" ],
		[ 'divmod(17, -5.0, r[]); r[0]',                 "-3\n2.0\n" ],
		[ 'divmod(-17, 0.5, r[]); r[0]',                 "-34\n0\n" ],
		[ 'divmod(-17, 1000000000, r[]); r[0]',          "0\n-17\n" ],
		[ 'divmod(-1999999999, 1000000000, r[]); r[0]',  "-1\n-999999999\n" ],
		[ 'divmod(-170000000000000000000, 3000000000000000000, r[]); r[0]',
			"-56\n-2000000000000000000\n" ],
		[ 'scale = 3; divmod(17.5, 5, r[]); r[0]',       "3.500\n0\n" ],
		[ 'scale = 3; divmod(10, 3, r[]); r[0]',         "3.333\n.001\n" ],
		[ 'scale = 2; divmod(1, 3.000, r[]); r[0]',      ".33\n.01000\n" ],
		[ 'scale = 2; divmod(-10, 3, r[]); r[0]',        "-3.33\n-.01\n" ],
		[ 'scale = 1; divmod(-17, 5, r[]); r[0]',        "-3.4\n0\n" ],
		[ 'r[3] = 9; divmod(17, 5, r[]); r[0]; r[3]',    "3\n2\n9\n" ],
		[ 'x = divmod(17, 5, r[]); x; r[0]',             "3\n2\n" ],
		[ 'length(r[]); divmod(17, 5, r[]); length(r[])', "1\n3\n1\n" ],
		[ 'divmod(17, 5, r [ ] )',                       "3\n" ],
		[ 'define f() { auto r[]; x = divmod(7, 2, r[]); return r[0] }; f(); r[0]', "1\n0\n" ],
		[ 'define f(*a[]) { return divmod(9, 4, a[]) }; f(q[]); q[0]', "2\n1\n" ],
		[ 'define f(a[]) { return divmod(9, 4, a[]) + a[0] }; f(q[]); q[0]', "3\n0\n" ],
		[ 'divmod(17, 0, r[])',                          '', math_error('divide by 0'), 1 ],
		[ 'divmod(1/0, 5, r[])',                         '', math_error('divide by 0'), 1 ],
		[ 'divmod',                                      '', parse_error('bad token'), 2 ],
		[ 'divmod()',                                    '', parse_error('empty expression'), 2 ],
		[ 'divmod(17)',                                  '', parse_error('bad expression'), 2 ],
		[ 'divmod(17,)',                                 '', parse_error('bad expression'), 2 ],
		[ 'divmod(17, 5)',                               '', parse_error('bad expression'), 2 ],
		[ 'divmod(17, 5, )',                             '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, r)',                            '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, 1)',                            '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, r[1])',                         '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, r[)',                           '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, r[]',                           '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, r[], 1)',                       '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, *r[])',                         '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, (r[]))',                        '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, r[]+1)',                        '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, abs[])',                        '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, ibase[])',                      '', parse_error('bad token'), 2 ],
		[ "divmod(17, 5,\nr[])",                         '', parse_error('bad token'), 2 ],
		[ "divmod(17, 5, r[]\n)",                        '', parse_error('bad token'), 2 ],
		[ 'divmod(17, 5, r[]) = 1',                      '', parse_error($bad_assignment), 2 ],
		[ 'divmod(17, 5, r[])++',                        '', parse_error($bad_assignment), 2 ],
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

# This is a deliberate difference from bc 6.7.6. When scale is 0, a
# and b are integers, and b is less than 10^9 (one of that bc's
# internal 9-digit limbs), its divmod(a, b, r[]) loses the signs:
# divmod(-17, 5, r[]) gives 3 and r[0] = 2. bin/bc-experiment gives
# the same results as a / b and a % b, -3 and -2.
subtest 'divmod with negative integers matches / and %' => sub {
	plan skip_all => 'bc 6.7.6 drops the signs in these cases'
		if defined $ENV{BC_REFERENCE};
	my @cases = (
		[ '-17, 5',          "-3\n-2\n" ],
		[ '17, -5',          "-3\n2\n" ],
		[ '-17, -5',         "3\n-2\n" ],
		[ '-1, 5',           "0\n-1\n" ],
		[ '-5, 5',           "-1\n0\n" ],
		[ '-17, 999999999',  "0\n-17\n" ],
		[ '-1999999999, 999999999', "-2\n-1\n" ],
		[ '-1000000000000000000000, 7', "-142857142857142857142\n-6\n" ],
		);
	foreach my $case ( @cases ) {
		my( $numbers, $output ) = @$case;
		my( $a, $b ) = split /,\s*/, $numbers;
		check_bc( "$a / $b; $a % $b\n", [], $output );
		check_bc( "divmod($numbers, r[]); r[0]\n", [], $output );
		}
	};

# With -c, a letter that is too big for ibase counts as ibase - 1, but
# a digit 0 to 9 never changes, and neither does a number that is just
# one character. -C turns that off, which is the default, and the last
# of -c and -C wins. The exponent of scientific notation is a number
# of its own.
subtest 'digit clamping' => sub {
	my @cases = (
		# program               with -c          with -C
		[ 'ibase=3; AB',        "8\n",           "41\n" ],
		[ 'ibase=3; A',         "10\n",          "10\n" ],
		[ 'ibase=3; 0A',        "2\n",           "10\n" ],
		[ 'ibase=3; 2A',        "8\n",           "16\n" ],
		[ 'ibase=3; Z.',        "2\n",           "35\n" ],
		[ 'ibase=3; .3',        "1.0\n",         "1.0\n" ],
		[ 'ibase=2; 12',        "4\n",           "4\n" ],
		[ 'ibase=2; 9',         "9\n",           "9\n" ],
		[ 'ibase=2; 1.21',      "2.25\n",        "2.25\n" ],
		[ 'ibase=8; 19',        "17\n",          "17\n" ],
		[ 'ibase=16; FG',       "255\n",         "256\n" ],
		[ 'ibase=16; G',        "16\n",          "16\n" ],
		[ 'ibase=16; 1Z',       "31\n",          "51\n" ],
		[ 'ibase=16; Z0',       "240\n",         "560\n" ],
		[ 'ibase=36; ZZ',       "1295\n",        "1295\n" ],
		[ 'AB; 1A',             "99\n19\n",      "111\n20\n" ],
		[ 'A.5; .A',            "9.5\n.9\n",     "10.5\n1.0\n" ],
		[ 'ibase=3; x = 22; x', "8\n",           "8\n" ],
		[ 'ibase=2; ibase = 10; ibase', "2\n",   "2\n" ],
		[ '1eA; 1e1A',          "10000000000\n10000000000000000000\n",
		                        "10000000000\n100000000000000000000\n" ],
		[ 'Ae1; A.e1; 1Ae1',    "100\n90\n190\n", "100\n100\n200\n" ],
		[ 'Ze-1',               "3.5\n",         "3.5\n" ],
		);
	foreach my $case ( @cases ) {
		my( $input, $clamped, $unclamped ) = @$case;
		check_bc( "$input\n", [ '-c' ], $clamped );
		check_bc( "$input\n", [ '--digit-clamp' ], $clamped );
		check_bc( "$input\n", [ '-C' ], $unclamped );
		check_bc( "$input\n", [ '--no-digit-clamp' ], $unclamped );
		check_bc( "$input\n", [], $unclamped );
		}

	check_bc( "1A\n", [ '-c', '-C' ], "20\n" );
	check_bc( "1A\n", [ '-C', '-c' ], "19\n" );
	check_bc( "1A\n", [ '-s', '-c' ], "19\n" );
	check_bc( "x = read(); x\n1A\n", [ '-c' ], "19\n" );
	};

# With -r KEYWORD, the keyword is an ordinary name everywhere, for a
# variable, an array, a function, a parameter, or an auto. Even with
# -r last, . is still the last value printed.
subtest 'redefined keywords' => sub {
	my $undefined = sub { runtime_error("undefined function: $_[0]()") };
	my @cases = (
		[ abs      => 'define abs(x) { if (x < 0) return -x; return x }; abs(-3)', "3\n" ],
		[ abs      => 'abs = 5; abs',                                    "5\n" ],
		[ abs      => 'abs[1] = 2; abs[1]',                              "2\n" ],
		[ abs      => 'abs',                                             "0\n" ],
		[ abs      => 'define f(abs) { return abs }; f(4)',              "4\n" ],
		[ abs      => 'define f() { auto abs; abs = 2; return abs }; f()', "2\n" ],
		[ abs      => 'abs(-3)',                    '', $undefined->('abs'), 3 ],
		[ halt     => 'halt = 1; halt; 5',                               "1\n5\n" ],
		[ halt     => 'halt',                                            "0\n" ],
		[ print    => 'print = 3; print',                                "3\n" ],
		[ print    => 'print 3',                    '', parse_error('bad expression'), 2 ],
		[ last     => 'last = 4; last',                                  "4\n" ],
		[ last     => '5; last',                                         "5\n0\n" ],
		[ last     => '5; .',                                            "5\n5\n" ],
		[ last     => '7; last; .',                                      "7\n0\n0\n" ],
		[ else     => 'else = 1; else',                                  "1\n" ],
		[ else     => 'if (1) 2 else 3',            '', parse_error('bad expression'), 2 ],
		[ continue => 'for (i = 0; i < 2; i++) continue',                "0\n0\n" ],
		[ continue => 'continue = 9; continue',                          "9\n" ],
		[ read     => 'read = 2; read',                                  "2\n" ],
		[ read     => 'read()',                     '', $undefined->('read'), 3 ],
		[ limits   => 'limits',                                          "0\n" ],
		[ limits   => 'limits = 1; limits',                              "1\n" ],
		[ stream   => 'stream = 1; stream',                              "1\n" ],
		[ stream   => 'stream 65',                  '', parse_error('bad expression'), 2 ],
		[ maxibase => 'maxibase = 3; maxibase',                          "3\n" ],
		[ maxibase => 'maxibase()',                 '', $undefined->('maxibase'), 3 ],
		[ divmod   => 'divmod(7, 2, r[])',          '', $undefined->('divmod'), 3 ],
		[ modexp   => 'define modexp(a, b, c) { return a + b + c }; modexp(1, 2, 3)', "6\n" ],
		[ asciify  => 'asciify(65)',                '', $undefined->('asciify'), 3 ],
		[ is_number => 'is_number = 2; is_number',                       "2\n" ],
		[ is_number => 'is_number(1)',              '', $undefined->('is_number'), 3 ],
		[ seed     => 'seed = 3; seed',                                  "3\n" ],
		[ rand     => 'rand = 3; rand',                                  "3\n" ],
		[ irand    => 'irand(5)',                   '', $undefined->('irand'), 3 ],
		[ line_length => 'line_length = 4; line_length',                 "4\n" ],
		[ line_length => 'line_length()',           '', $undefined->('line_length'), 3 ],
		);
	foreach my $case ( @cases ) {
		my( $keyword, $input, $output, $error, $rc ) = @$case;
		check_bc( "$input\n", [ '-r', $keyword ], $output, $error, $rc );
		}

	# the other keywords stay keywords
	check_bc( "abs = 1; halt\n", [ qw(-r abs) ], '' );

	# a redefined keyword is a long name to -s and -w
	my $long = 'POSIX does not allow names longer than 1 character: abs';
	check_bc( "abs = 5; abs\n", [ qw(-s -r abs) ], '', parse_error($long), 2 );
	check_bc( "abs = 5; abs\n", [ qw(-w -r abs) ], "5\n",
		"\nWarning: $long\n    <stdin>:1\n\n" x 2, 0 );
	};

# An e at the very end of the text, with no newline after it, is a bad
# character that bc shows as a 0 byte.
subtest 'scientific notation at the end of the text' => sub {
	check_bc( '1e',  [], '', parse_error(qq(bad character '\0')), 2 );
	check_bc( '1e-', [], '', parse_error(qq(bad character '\0')), 2 );
	};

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
