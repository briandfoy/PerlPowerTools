use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';
require './t/bc-experiment/lib/harness.pl';

# Strings as values: assigning them, passing and returning them,
# is_number(), is_string(), length(), asciify(), stream, and read()
# of a string. Each case runs a bc program from standard input. The
# expected results come from /usr/bin/bc (Gavin D. Howard's bc 6.7.6).
# To check this table against a real bc instead of bin/bc-experiment,
# set BC_REFERENCE to that program:
#
#	BC_REFERENCE=/usr/bin/bc prove t/bc-experiment/strings.t

delete $ENV{BC_DEBUG};
delete $ENV{BC_LINE_LENGTH};
delete $ENV{POSIXLY_CORRECT};

my $program = 'bin/bc-experiment';

sanity_test($program);

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	};

my $wrong_type = runtime_error('variable or array element is the wrong type');

# The call stack after an error inside functions: innermost first.
sub in_calls {
	my( $kind, $message, @functions ) = @_;
	my $i = 0;
	return "\n$kind error: $message\n"
		. join( '', map { '    ' . $i++ . ": $_()\n" } @functions )
		. '    ' . $i . ": (main)\n\n";
	}

my @tables = (
	# A string by itself as a statement prints as it is, with no
	# newline. Any other string value prints like print does, with its
	# escapes, and then a newline. Neither changes last.
	[ 'printing strings',
		[ '"a\nb"',                                 'a\nb' ],
		[ '"a\qb\\\\c\d"',                          'a\qb\\\\c\d' ],
		[ 'x = "abc"; x',                           "abc\n" ],
		[ 'x = "abc"; x; 5',                        "abc\n5\n" ],
		[ 'x = "a\nb"; x',                          "a\nb\n" ],
		[ 'x = "a\qb\\\\c\d"; x',                   "a\"b\\c\\d\n" ],
		[ 'x = "tab\there"; x',                     "tab\there\n" ],
		[ 'x = ""; x',                              "\n" ],
		[ '("abc")',                                "abc\n" ],
		[ '("a\nb")',                               "a\nb\n" ],
		[ '("abc"); 1',                             "abc\n1\n" ],
		[ 'x = "abc"; (x)',                         "abc\n" ],
		[ 'a[0] = "s"; a[0]',                       "s\n" ],
		[ 'x = "a"; x; x',                          "a\na\n" ],
		[ 'x = "abc"; obase = 16; x',               "abc\n" ],
		[ 'x = "a\nb"; print x, "\n"',              "a\nb\n" ],
		[ 'x = "a\qb\\\\c\d"; print x',             "a\"b\\c\\d" ],
		[ 'a[0] = "s"; print a[0], "!\n"',          "s!\n" ],
		[ 'x = "abc"; print x, 1, x, "\n"',         "abc1abc\n" ],
		[ 'x = "abc"; print (x), "\n"',             "abc\n" ],
		[ 'x = "abc"; last',                        "0\n" ],
		[ 'x = "abc"; x; last',                     "abc\n0\n" ],
		[ '5; x = "abc"; x; last',                  "5\nabc\n5\n" ],
		[ 'x = "abc"; print x; last',               "abc0\n" ],
		[ 'x = "s"; print x; .',                    "s0\n" ],
		[ '"a"; "b"',                               'ab' ],
		[ '"a" "b"',                                '', parse_error('bad token'), 2 ],
		[ '"abc" + 1',                              '', parse_error('bad token'), 2 ],
		],

	# Only a string, a call, or read() can be assigned: copying a
	# string from a variable or an array element is an error.
	[ 'assigning strings',
		[ 'x = y = "q"; x; y',                      "q\nq\n" ],
		[ 'x = ("abc"); x',                         "abc\n" ],
		[ 'x = "a"; x = 5; x',                      "5\n" ],
		[ 'x = 5; x = "a"; x',                      "a\n" ],
		[ 'x = "abc"; x = "def"; x',                "def\n" ],
		[ 'x = "abc"; x[0] = 1; x',                 "abc\n" ],
		[ 'define f() { return "abc" }; x = f(); x', "abc\n" ],
		[ 'define f(x) { return x }; y = f("abc"); y', "abc\n" ],
		[ 'x = "abc"; y = x; y',                    '', $wrong_type, 3 ],
		[ 'x = "abc"; y = (x); y',                  '', $wrong_type, 3 ],
		[ 'x = "abc"; x = x; x',                    '', $wrong_type, 3 ],
		[ 'x = "abc"; y = z = x',                   '', $wrong_type, 3 ],
		[ 'x = "abc"; a[0] = x',                    '', $wrong_type, 3 ],
		[ 'a[0] = "s"; y = a[0]',                   '', $wrong_type, 3 ],
		[ 'y = 9; x = "a"; y = x; y',               '', $wrong_type, 3 ],
		[ 'x = "abc"; last = x; last',              '', $wrong_type, 3 ],
		[ 'last = "abc"; last',                     '', $wrong_type, 3 ],
		[ 'scale = "a"',                            '', $wrong_type, 3 ],
		[ 'ibase = "a"',                            '', $wrong_type, 3 ],
		[ 'x = "abc"; scale = x',                   '', $wrong_type, 3 ],
		],

	[ 'strings in functions',
		[ 'define f(x) { return x }; f("abc")',     "abc\n" ],
		[ 'define f() { return "abc" }; f()',       "abc\n" ],
		[ 'define f() { return ("abc") }; f()',     "abc\n" ],
		[ 'x = "abc"; define f(y) { return y }; f(x)', "abc\n" ],
		[ 'x = "abc"; define f() { return x }; f()', "abc\n" ],
		[ 'define f(x) { print x, "\n" }; f("abc")', "abc\n0\n" ],
		[ 'define void f(x) { print x }; f("hi")',  'hi' ],
		[ 'define f(x) { x = "in"; return 0 }; x = "out"; f(1); x', "0\nout\n" ],
		[ 'x = "abc"; define f(x) { return 0 }; f(x)', "0\n" ],
		[ 'define f() { auto x; x = "loc"; return x }; f()', "loc\n" ],
		[ 'define f(x) { return is_string(x) }; f("a"); f(1)', "1\n0\n" ],
		[ 'define f(x[]) { return 1 }; f("a")',     '', $wrong_type, 3 ],
		[ 'define f(x) { auto y; y = x; return 7 }; f("abc")',
			'', in_calls( 'Runtime', 'variable or array element is the wrong type', 'f' ), 3 ],
		[ 'define f(x) { return x + 1 }; f("a")',
			'', in_calls( 'Runtime', 'variable or array element is the wrong type', 'f' ), 3 ],
		[ 'define f() { return "abc" }; f() + 1',   '', $wrong_type, 3 ],
		],

	[ 'strings are not numbers',
		map( { [ $_, '', $wrong_type, 3 ] }
			'x = "abc"; x + 1', 'x = "abc"; -x', 'x = "abc"; !x', 'x = "abc"; x == x',
			'x = "abc"; x < 1', 'x = "abc"; x++', 'x = "abc"; ++x', 'x = "abc"; x += 1',
			'x = 1; x += "a"', 'x = "abc"; x$', 'x = "abc"; x @ 2', 'x = "abc"; x && 1',
			'x = "abc"; if (x) 1', 'x = "abc"; while (x) break', 'if ("a") 1',
			'x = "abc"; sqrt(x)', 'x = "abc"; abs(x)', 'x = "abc"; scale(x)',
			'x = "abc"; scale(x$)', 'x = "abc"; (x)$', '1 + "abc"', '-"abc"',
			'x = "abc"; a[0] = 1; a[x]', 'x = "abc"; a[x] = 1',
			'x = "a"; x = x + 1; x', 'x = "abc"; is_number(x + 1)',
			'x = "abc"; for (i = x; i < 1; i++) 1',
			'divmod(5, "a", r[])', 'divmod("a", 5, r[])', 'modexp(2, "a", 5)',
			'asciify(65) + 1',
			),
		[ '1/0 + "a"',                              '', math_error('divide by 0'), 1 ],
		[ 'x = "abc"; for (x; 0; ) 1',              '' ],
		],

	[ 'is_number, is_string, and length',
		[ 'is_number(5); is_number("a")',           "1\n0\n" ],
		[ 'is_string("a"); is_string(5)',           "1\n0\n" ],
		[ 'x = "a"; is_string(x); is_number(x)',    "1\n0\n" ],
		[ 'is_string(x); is_number(x)',             "0\n1\n" ],
		[ 'a[0] = "z"; is_string(a[0])',            "1\n" ],
		[ 'define f() { return "abc" }; is_string(f())', "1\n" ],
		[ 'length("abc"); length(""); length("a\nb")', "3\n0\n4\n" ],
		[ 'x = "abc"; length(x); length(x) + 1',    "3\n4\n" ],
		[ 'a[0] = "xyz"; length(a[0])',             "3\n" ],
		[ 'define f() { return "abc" }; length(f())', "3\n" ],
		[ 'is_number()',                            '', parse_error('empty expression'), 2 ],
		[ 'is_string',                              '', parse_error('bad token'), 2 ],
		[ 'is_string(1, 2)',                        '', parse_error('bad expression'), 2 ],
		[ 'define void f() { }; is_number(f())',    '', runtime_error('cannot use a void value in an expression'), 3 ],
		],

	# asciify() makes a one-character string: the first character of a
	# string, or a number, cut to an integer, made positive, and taken
	# mod 256. With an array, it does that for each element, up to the
	# first character 0.
	[ 'asciify',
		[ 'asciify(65)',                            "A\n" ],
		[ 'asciify(65 + 256); asciify(321)',        "A\nA\n" ],
		[ 'asciify(-65); asciify(65.9)',            "A\nA\n" ],
		[ 'asciify(10)',                            "\n\n" ],
		[ 'asciify(-1); asciify(127.5); asciify(200)', "\001\n\177\n\310\n" ],
		[ 'asciify(99999999999999999999999)',       "\377\n" ],
		[ 'asciify(0); length(asciify(0))',         "\n0\n" ],
		[ 'asciify(256)',                           "\n" ],
		[ 'asciify("hello"); asciify("")',          "h\n\n" ],
		[ 'x = "zed"; asciify(x)',                  "z\n" ],
		[ 'x = asciify(66); x; is_string(x)',       "B\n1\n" ],
		[ 'length(asciify(65))',                    "1\n" ],
		[ 'print asciify(72), asciify(73), "\n"',   "HI\n" ],
		[ 'a[0] = 72; a[1] = 105; asciify(a[])',    "Hi\n" ],
		[ 'a[0] = 72; a[1] = 105; x = asciify(a[]); x; length(x)', "Hi\n2\n" ],
		[ 'a[0] = "Hey"; a[1] = 105; asciify(a[])', "Hi\n" ],
		[ 'a[0] = 72; a[1] = 0; a[2] = 33; asciify(a[])', "H\n" ],
		[ 'a[2] = 33; asciify(a[])',                "\n" ],
		[ 'asciify(b[])',                           "\n" ],
		[ 'asciify(1/0)',                           '', math_error('divide by 0'), 1 ],
		[ 'asciify(a[] + 1)',                       '', $wrong_type, 3 ],
		[ 'asciify()',                              '', parse_error('empty expression'), 2 ],
		[ 'asciify(1, 2)',                          '', parse_error('bad expression'), 2 ],
		[ 'asciify',                                '', parse_error('bad token'), 2 ],
		[ 'asciify(1 + a[])',                       '', parse_error('bad expression'), 2 ],
		],

	# stream prints a string as it is, and a number as bytes: its
	# absolute value in base 256, with the digits that bc would print
	# after the radix point but no radix point.
	[ 'stream',
		[ 'stream 65',                              'A' ],
		[ 'stream 72, 105, 10',                     "Hi\n" ],
		[ 'stream 18537; stream 4276803',           'HiABC' ],
		[ 'stream 65 + 256; stream 256',            "\001A\001\000" ],
		[ 'stream 0',                               "\000" ],
		[ 'stream -65; stream -65.25',              'AA@' ],
		[ 'stream 65.9; stream 65.5; stream 0.5',   "A\346A\200\200" ],
		[ 'stream 65.001; stream 65.00',            "A\000AA\000" ],
		[ 'scale = 3; stream 1/3',                  'U?' ],
		[ 'obase = 16; stream 65',                  'A' ],
		[ 'stream "hi\n"',                          'hi\n' ],
		[ 'x = "a\nb"; stream x',                   'a\nb' ],
		[ 'x = "str"; stream x',                    'str' ],
		[ 'stream ("abc"); stream asciify(66)',     'abcB' ],
		[ 'stream x',                               "\000" ],
		[ 'x = 5; stream x; x',                     "\0055\n" ],
		[ 'stream 1, "a", 2',                       "\001a\002" ],
		[ 'stream 65; last',                        "A0\n" ],
		[ 'stream 72; 5',                           "H5\n" ],
		[ 'stream',                                 '', parse_error('bad print or stream statement'), 2 ],
		[ 'stream "x",',                            '', parse_error( 'bad expression', 2 ), 2 ],
		[ 'stream 1/0',                             '', math_error('divide by 0'), 1 ],
		],

	[ 'strings in the math library',
		map( { [ $_, '', in_calls( 'Runtime', 'variable or array element is the wrong type', substr( $_, 0, 1 ) ), 3 ] }
			's("a")', 'a("a")', 'e("a")', 'j("a", 1)', 'j(1, "a")' ),
		],
	);

# The math library cases need -l, and the rest don't mind it, but run
# them without it so that scale stays 0.
foreach my $table ( @tables ) {
	my( $label, @cases ) = @$table;
	my @args = $label =~ /math library/ ? ('-l') : ();
	subtest $label => sub {
		foreach my $case ( @cases ) {
			my( $input, $output, $error, $rc ) = @$case;
			check_bc( "$input\n", \@args, $output, $error, $rc );
			}
		};
	}

subtest 'read() of a string' => sub {
	my @cases = (
		[ qq("abc"\n),     "abc\n1\n" ],
		[ qq("a\\nb"\n),   "a\nb\n1\n" ],
		[ qq(("abc")\n),   "abc\n1\n" ],
		[ "x\n",           "0\n0\n" ],
		);
	foreach my $case ( @cases ) {
		my( $line, $output ) = @$case;
		check_bc( "x = read(); x; is_string(x)\n$line", [], $output );
		}
	check_bc( qq(read()\n"zz"\n), [], "zz\n" );
	check_bc( qq(y = "q"\nx = read(); x\ny\n), [], "q\n" );
	check_bc( qq(x = read()\n"abc" + 1\n), [], '',
		"\nRuntime error: variable or array element is the wrong type\n    0: (read)\n    1: (main)\n\n", 3 );
	};

# A string anywhere other than by itself or in print is an extension
# to POSIX bc.
subtest 'standard mode' => sub {
	my $message = 'POSIX does not allow strings to be assigned to variables or arrays';
	foreach my $input ( 'x = "a"', 'a[0] = "a"', 'define f() { return "a" }',
			'length("abc")', 'x = ("a")', '("a")' ) {
		check_bc( "$input\n", [ '-s' ], '', parse_error($message), 2 );
		}
	check_bc( qq(x = "a"; x\n), [ '-w' ], "a\n", "\nWarning: $message\n    <stdin>:1\n\n" );
	check_bc( qq("a"\n), [ '-s' ], 'a' );
	check_bc( qq(print "a"\n), [ '-w' ], 'a',
		"\nWarning: POSIX does not allow the following keyword: print\n    <stdin>:1\n\n" );
	foreach my $keyword ( qw(asciify is_string is_number stream) ) {
		my $input = $keyword eq 'stream' ? 'stream 65' : "$keyword(65)";
		check_bc( "$input\n", [ '-s' ], '',
			parse_error("POSIX does not allow the following keyword: $keyword"), 2 );
		}
	check_bc( qq(x = read()\n"q"\n), [ '-w' ], '',
		"\nWarning: POSIX does not allow the following keyword: read\n    <stdin>:1\n\n"
		. "\nWarning: $message\n    <stdin>:1\n\n" );
	};

done_testing();
