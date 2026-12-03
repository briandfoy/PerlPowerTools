use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';
require './t/bc-experiment/lib/harness.pl';

# Arrays and functions: define, auto, return, calls, array parameters,
# and the errors they make, including the call stack that bc prints
# for errors inside functions. Each case runs a bc program from
# standard input. The expected results come from /usr/bin/bc (Gavin
# D. Howard's bc 6.7.6). To check this table against a real bc
# instead of bin/bc-experiment, set BC_REFERENCE to that program:
#
#	BC_REFERENCE=/usr/bin/bc prove t/bc-experiment/functions.t

delete $ENV{BC_DEBUG};
delete $ENV{BC_LINE_LENGTH};

my $program = 'bin/bc-experiment';

sanity_test($program);

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	};

my $bad_assignment = 'bad assignment: left side must be scale, ibase, obase, seed, last, var, or array element';
my $wrong_type     = 'variable or array element is the wrong type';

# The call stack after an error inside functions: innermost first.
sub in_calls {
	my( $kind, $message, @functions ) = @_;
	my $i = 0;
	return "\n$kind error: $message\n"
		. join( '', map { '    ' . $i++ . ": $_()\n" } @functions )
		. '    ' . $i . ": (main)\n\n";
	}

my @tables = (
	[ 'arrays',
		[ 'a[1] = 5; a[1]; a[2]',            "5\n0\n" ],
		[ 'a[1]',                            "0\n" ],
		[ 'a[3.7] = 2; a[3]',                "2\n" ],
		[ 'a[1]++; a[1]',                    "0\n1\n" ],
		[ 'a[1]--',                          "0\n" ],
		[ 'a[1] += 3; a[1]',                 "3\n" ],
		[ '++a[2]',                          "1\n" ],
		[ 'i = 0; a[i++] = i++; a[0]; i',    "1\n2\n" ],
		[ 'a = 3; a[0] = 4; a; a[0]',        "3\n4\n" ],
		[ 'a[1] = 2',                        '' ],
		[ '(a[1] = 2)',                      "2\n" ],
		[ '(a[1]) = 2',                      "2\n" ],
		[ 'x[0]=1; x[0]+++1',                "2\n" ],
		[ 'a[ibase]=7; a[10]',               "7\n" ],
		[ 'a[sqrt(16)] = 3; a[4]',           "3\n" ],
		[ 'a[-1] = 2',                       '', math_error('negative number'), 1 ],
		[ 'a[-1]',                           '', math_error('negative number'), 1 ],
		[ 'a[-0.5]',                         '', math_error('negative number'), 1 ],
		[ 'a[99999999999999999999]',         '', math_error('overflow: number cannot fit'), 1 ],
		[ 'a[]',                             '', parse_error('bad expression'), 2 ],
		[ 'a[]=1',                           '', parse_error('bad expression'), 2 ],
		[ 'a[',                              '', parse_error( 'bad expression', 2 ), 2 ],
		[ 'a[1',                             '', parse_error( 'bad token', 2 ), 2 ],
		[ 'a[1 2]',                          '', parse_error('bad expression'), 2 ],
		[ 'a[1] = 2; (a[1])++',              '', parse_error($bad_assignment), 2 ],
		],

	[ 'define and return',
		[ 'define f(x) { return (x * 2) }; f(3)',       "6\n" ],
		[ 'define f(x) { return x * 2 }; f(3)',         "6\n" ],
		[ 'define f() { return }; f()',                 "0\n" ],
		[ 'define f() { return () }; f()',              "0\n" ],
		[ 'define f() { }; f()',                        "0\n" ],
		[ 'define f() { 5 }; f()',                      "5\n0\n" ],
		[ 'define f() { return (1) + 2 }; f()',         "3\n" ],
		[ "define f(x) {\nreturn (x)\n}\nf(4)",         "4\n" ],
		[ "define f(x)\n{ return (x) }\nf(4)",          "4\n" ],
		[ "define f() { return 1 }\nf()",               "1\n" ],
		[ 'define f() { return 1 } 5',                  "5\n" ],
		[ 'define f() { return 1 }; f(); f(); 3',       "1\n1\n3\n" ],
		[ 'define f(x,y) { return x - y }; f(5, 3)',    "2\n" ],
		[ 'define f(x) { return x }; f(1) + f(2)',      "3\n" ],
		[ 'define f() { return }; x = f(); x',          "0\n" ],
		[ 'define f(x) { return x }; define f(x) { return 2 * x }; f(3)', "6\n" ],
		[ 'f = 1; define f() { return 2 }; f; f()',     "1\n2\n" ],
		[ 'define f(x) { return x }; f',                "0\n" ],
		[ 'define f(n) { if (n < 2) return (1); return (n * f(n - 1)) }; f(10)', "3628800\n" ],
		[ 'define f() { while (1) return 3 }; f()',     "3\n" ],
		[ 'define f() { auto i; for (i = 0; i < 3; i++) i; return i }; f()', "0\n1\n2\n3\n" ],
		[ 'define f() { print "hi\n" }; f()',           "hi\n0\n" ],
		[ 'define f() { scale = 5 }; f(); scale',       "0\n5\n" ],
		[ 'define f() { quit }; 5',                     '' ],
		[ 'define f(x)',                                '' ],
		],

	[ 'locals',
		[ 'define f(x) { auto y; y = x + 1; return (y) }; f(1); y', "2\n0\n" ],
		[ 'define f(x) { x = 5 }; x = 1; f(2); x',                 "0\n1\n" ],
		[ 'define f(x) { x++; return x }; y = 5; f(y); y',         "5\n6\n5\n" ],
		[ 'define f() { auto a; a = 7; return g() }; define g() { return a }; a = 1; f(); a', "7\n1\n" ],
		[ 'define f() { auto a, b[]; a = 1; b[0] = 2; return a + b[0] }; f()', "3\n" ],
		[ 'define f(x) { auto a[]; a[0] = x; return a[0] }; f(6)', "6\n" ],
		],

	# The auto names may be separated by spaces as well as commas, and
	# only newlines may come before auto.
	[ 'auto lists',
		[ 'y = 9; define f() { auto x y; y = 5; return y }; f(); y',  "5\n9\n" ],
		[ 'y = 9; define f() { auto x y[] z; y = 5; z = 3; return y + z }; f(); y; z', "8\n5\n0\n" ],
		[ 'define f() { auto x[] y[]; return 7 }; f()',             "7\n" ],
		[ 'define f() { auto x[]y; return 7 }; f()',                "7\n" ],
		[ 'define f() { auto x ,y; return 7 }; f()',                "7\n" ],
		[ 'define f() { auto x[ ]; return 7 }; f()',                "7\n" ],
		[ "define f() {\n\n auto x; return 7 }; f()",                "7\n" ],
		[ 'define f() { auto x }; f()',                             "0\n" ],
		[ "define f() { auto x\n}\nf()",                            "0\n" ],
		[ 'define f() { auto abs }',         '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto sqrt }',        '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto print }',       '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto maxibase }',    '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto scale }',       '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto last }',        '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto . }',           '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto auto }',        '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto abs[] }',       '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto 1 }',           '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto -x }',          '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto ; }',           '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto }',             '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto , x }',         '', parse_error('no auto variable found'), 2 ],
		[ 'define f() { auto x, abs }',      '', parse_error('bad function definition'), 2 ],
		[ 'define f() { auto x, 1 }',        '', parse_error('bad function definition'), 2 ],
		[ 'define f() { auto x[], sqrt }',   '', parse_error('bad function definition'), 2 ],
		[ 'define f() { auto x, }',          '', parse_error('bad function definition'), 2 ],
		[ 'define f() { auto x,, y }',       '', parse_error('bad function definition'), 2 ],
		[ "define f() { auto x,\ny }",       '', parse_error('bad function definition'), 2 ],
		[ 'define f() { auto x[ }',          '', parse_error('bad function definition'), 2 ],
		[ 'define f() { auto x[1] }',        '', parse_error('bad function definition'), 2 ],
		[ 'define f() { auto x 1 }',         '', parse_error('bad token'), 2 ],
		[ 'define f() { auto x abs }',       '', parse_error('bad token'), 2 ],
		[ 'define f() { auto x { }',         '', parse_error('bad token'), 2 ],
		[ 'define f() { auto x ( }',         '', parse_error('bad token'), 2 ],
		[ 'define f() { auto x = 1 }',       '', parse_error('bad token'), 2 ],
		[ 'define f() { auto x; auto y }',   '', parse_error('bad token'), 2 ],
		[ 'define f() { auto x, y; auto z }', '', parse_error('bad token'), 2 ],
		[ "define f() { auto x\n\nauto y }", '', parse_error( 'bad token', 3 ), 2 ],
		[ 'define f() { ; auto x }',         '', parse_error('bad token'), 2 ],
		[ "define f() { ;;\n; auto x }",     '', parse_error( 'bad token', 2 ), 2 ],
		[ "define f() { auto x\n, y }",      '', parse_error( 'bad token', 2 ), 2 ],
		[ 'define f() { auto x x }',         '', parse_error('function parameter or auto "x" already exists'), 2 ],
		],

	[ 'array parameters',
		[ 'define f(x[]) { return x[1] }; a[1] = 9; f(a[])',             "9\n" ],
		[ 'define f(x[]) { x[1] = 5 }; a[1] = 9; f(a[]); a[1]',          "0\n9\n" ],
		[ 'define f(a[]) { a[0]++ ; return a[0] }; a[0] = 1; f(a[]); a[0]', "1\n2\n1\n" ],
		[ 'define f(x, y[]) { return x + y[0] }; b[0] = 2; f(1, b[])',   "3\n" ],
		[ 'define f(x[]) { return x[1] }; f(3)',          '', runtime_error($wrong_type), 3 ],
		[ 'define f(x[]) { return x[0] }; a = 1; f(a)',   '', runtime_error($wrong_type), 3 ],
		[ 'define f(x[]) { return x[0] }; f(a[1])',       '', runtime_error($wrong_type), 3 ],
		[ 'define f(x) { return x }; a[1]=1; f(a[])',     '', runtime_error($wrong_type), 3 ],
		[ 'define f(x) { return x }; f(a[]+1)',           '', runtime_error($wrong_type), 3 ],
		],

	[ 'call errors',
		[ 'f(1)',                                    '', runtime_error('undefined function: f()'), 3 ],
		[ 'define f(x) { return x }; f()',           '', runtime_error('wrong number of parameters; need 1, have 0'), 3 ],
		[ 'define f(x) { return x }; f(1, 2)',       '', runtime_error('wrong number of parameters; need 1, have 2'), 3 ],
		[ 'define f() { return 1/0 }; f()',          '', in_calls( 'Math', 'divide by 0', 'f' ), 1 ],
		[ "define f() {\n1/0\n}\nf()",               '', in_calls( 'Math', 'divide by 0', 'f' ), 1 ],
		[ 'define f() { return 1/0 }; define g() { return f() }; g()',
			'', in_calls( 'Math', 'divide by 0', 'f', 'g' ), 1 ],
		[ 'define g() { return f() }; g()',          '', in_calls( 'Runtime', 'undefined function: f()', 'g' ), 3 ],
		[ 'define g() { return f(1) }; define f() { return 1 }; g()',
			'', in_calls( 'Runtime', 'wrong number of parameters; need 0, have 1', 'g' ), 3 ],
		[ 'define f(x) { return x }; f(1,)',         '', parse_error('bad token'), 2 ],
		[ 'define f(x) { return x }; f(,1)',         '', parse_error('bad expression'), 2 ],
		[ 'define f() { return 1 }; f() = 3',        '', parse_error($bad_assignment), 2 ],
		[ 'sqrt(4) = 3',                             '', parse_error($bad_assignment), 2 ],
		[ 'length(4) = 3',                           '', parse_error($bad_assignment), 2 ],
		[ 'scale(4) = 3',                            '', parse_error($bad_assignment), 2 ],
		[ 'define f(x) { return x }; (f(x)) = 2',    '', parse_error($bad_assignment), 2 ],
		[ 'f(= 2)',                                  '', parse_error($bad_assignment), 2 ],
		[ 'a[= 2]',                                  '', parse_error($bad_assignment), 2 ],
		],

	# bc evaluates all of the arguments, left to right, before it looks
	# for the function, counts the parameters, and then checks each
	# one from the last to the first.
	[ 'the order of call errors',
		[ 'g(1/0)',                                        '', math_error('divide by 0'), 1 ],
		[ 'define g(x) { return x }; g(1/0, 1)',           '', math_error('divide by 0'), 1 ],
		[ 'define g(x[]) { return 1 }; g(b[], 1/0)',       '', math_error('divide by 0'), 1 ],
		[ 'define g(x, y) { return x }; x = 1; g(x++, x++); x', "1\n3\n" ],
		[ 'define g(x, y) { return x }; g(b[], c[])',      '', runtime_error($wrong_type), 3 ],
		[ 'define g(x[], y[]) { return 1 }; g(1, 2)',      '', runtime_error($wrong_type), 3 ],
		],

	[ 'void functions',
		[ 'define void f() { print "hi\n" }; f()',          "hi\n" ],
		[ 'define void f() { print "hi\n"; return }; f()',  "hi\n" ],
		[ 'define void f() { return () }; f()',             '' ],
		[ 'define void f() { return; 1 }; f()',             '' ],
		[ 'define void f(x) { if (x) return; 5 }; f(1); f(0)', "5\n" ],
		[ 'define void f() { 5 }; f()',                     "5\n" ],
		[ 'define void f() { }; f(); f()',                  '' ],
		[ 'define void f() { }; (f())',                     '' ],
		[ 'define void f() { }; { f() }',                   '' ],
		[ 'define void f() { }; if (1) f() else f()',       '' ],
		[ 'define void f() { }; f(); 3',                    "3\n" ],
		[ 'define void f() { print "x\n" }; 5; f(); last',  "5\nx\n5\n" ],
		[ 'define void f() { }; for (f(); i < 2; i++) i',   "0\n1\n" ],
		[ 'define void f() { }; i = 0; for (; i < 2; f()) i++', "0\n1\n" ],
		[ 'define void f(x) { print x, "\n" }; f(7)',        "7\n" ],
		[ 'define void f() { auto x; x = 1 }; f()',          '' ],
		[ 'define void f() { }; define g() { f() }; g()',   "0\n" ],
		[ 'define f() { return 1 }; define void g() { f() }; g()', "1\n" ],
		[ 'define void f() { }; define f() { return 3 }; f()', "3\n" ],
		[ 'define f() { return 3 }; define void f() { }; f()', '' ],
		[ 'void = 3; void',                                 "3\n" ],
		[ 'void[0] = 2; void[0]',                           "2\n" ],
		[ 'define void() { return 4 }; void()',             "4\n" ],
		[ 'define void void() { print "v\n" }; void()',     "v\n" ],
		[ 'define void (x) { }',                            '' ],
		[ 'define voidf() { return 1 }; voidf()',           "1\n" ],
		[ 'define void f(*a[]) { a[0] = 6 }; f(b[]); b[0]', "6\n" ],
		[ 'define void f() { 1/0 }; f()',                   '', in_calls( 'Math', 'divide by 0', 'f' ), 1 ],
		[ 'define void f() { return 1 }',                   '', parse_error('cannot return a value from void function: f()'), 2 ],
		[ 'define void f() { return (1) }',                 '', parse_error('cannot return a value from void function: f()'), 2 ],
		[ 'define void f() { return x }',                   '', parse_error('cannot return a value from void function: f()'), 2 ],
		[ 'define void f() { return -1 }',                  '', parse_error('cannot return a value from void function: f()'), 2 ],
		[ "define void f() {\nreturn 2\n}",                 '', parse_error( 'cannot return a value from void function: f()', 2 ), 2 ],
		[ 'define void',                                    '', parse_error('bad function definition'), 2 ],
		[ 'define void f',                                  '', parse_error('bad function definition'), 2 ],
		[ 'define void 1() { }',                            '', parse_error('bad function definition'), 2 ],
		[ 'define void f() { }; f() = 1',                   '', parse_error($bad_assignment), 2 ],
		[ 'define void f() { }; f()++',                     '', parse_error($bad_assignment), 2 ],
		[ 'define void f() { }; ++f()',                     '', parse_error('bad token'), 2 ],
		],

	[ 'void values in expressions',
		map( { [ "define void f() { }; $_", '', runtime_error('cannot use a void value in an expression'), 3 ] }
			'x = f()', 'f() + 1', '-f()', 'f()$', 'f() < 1', 'f() && 1',
			'print f()', 'print f(), "\n"', 'if (f()) 1', 'while (f()) 1',
			'for (i = 0; f(); i++) 1', 'a[f()] = 1', 'x[0] = 1; x[f()]',
			'scale(f())', 'sqrt(f())', 'length(f())', 'x = 1; x = x + f()',
			'define g(x) { return x }; g(f())',
			'define g(x[]) { return x[0] }; g(f())',
			'define g(x, y) { return x }; g(b[], f())',
			'define f() { return 3 }; define void f() { }; x = f()',
			),
		[ 'define void f() { print "x\n" }; f() + 1',       "x\n", runtime_error('cannot use a void value in an expression'), 3 ],
		[ 'define void f() { }; print "a", f()',            'a', runtime_error('cannot use a void value in an expression'), 3 ],
		[ 'define void p() { print "p\n" }; define h() { print "h\n"; return 1 }; define g(x, y) { return x }; g(p(), h())',
			"p\nh\n", runtime_error('cannot use a void value in an expression'), 3 ],
		[ 'define void f() { }; define g(x) { return x }; g(f(), 1)',
			'', runtime_error('wrong number of parameters; need 1, have 2'), 3 ],
		[ 'define void f() { }; define g(x, y[]) { return x }; g(f(), 1)', '', runtime_error($wrong_type), 3 ],
		[ 'define void f() { }; define g(x, y) { return x }; g(f(), b[])',  '', runtime_error($wrong_type), 3 ],
		[ 'define void f() { }; h(f())',                    '', runtime_error('undefined function: h()'), 3 ],
		[ 'define void f() { }; define g(x, y) { return x }; g(1/0, f())', '', math_error('divide by 0'), 1 ],
		[ 'define void f() { }; define g() { return f() }; g()',
			'', in_calls( 'Runtime', 'cannot use a void value in an expression', 'g' ), 3 ],
		[ 'define void f() { }; define g() { auto x; x = f(); return x }; g()',
			'', in_calls( 'Runtime', 'cannot use a void value in an expression', 'g' ), 3 ],
		[ 'define void f() { print "in\n" }; define g() { return f() + 1 }; g()',
			"in\n", in_calls( 'Runtime', 'cannot use a void value in an expression', 'g' ), 3 ],
		],

	[ 'array references',
		[ 'define f(*a[]) { a[0] = 5 }; b[0] = 1; f(b[]); b[0]',       "0\n5\n" ],
		[ 'define f(*a[]) { return a[0] }; b[0] = 3; f(b[])',          "3\n" ],
		[ 'define f(*a[]) { a[1] = 7; return 0 }; f(b[]); b[1]',       "0\n7\n" ],
		[ 'define f(*a[], x) { a[0] = x; return 0 }; f(b[], 4); b[0]', "0\n4\n" ],
		[ 'define f(a, *b[]) { b[0] = a; return 0 }; f(3, c[]); c[0]', "0\n3\n" ],
		[ 'define f( * a [ ] ) { a[0] = 2; return 0 }; f(b[]); b[0]',  "0\n2\n" ],
		[ 'define f(*a[]) { a[0] = 1 }; f(a[]); a[0]',                 "0\n1\n" ],
		[ 'define f(*a[]) { a[0] = 5; a[1] = 6; return 0 }; f(b[]); b[0]; b[1]', "0\n5\n6\n" ],
		[ 'define f(*x[]) { x[0]++; return x[0] }; y[0] = 4; f(y[]); f(y[]); y[0]', "4\n5\n5\n6\n6\n" ],
		[ 'define f(*a[]) { return g(a[]) }; define g(*c[]) { c[2] = 9; return 1 }; f(d[]); d[2]', "1\n9\n" ],
		[ 'define f(*a[]) { a[0] = 1; return g(a[]) }; define g(c[]) { c[0] = 9; return c[0] }; f(d[]); d[0]', "9\n1\n" ],
		[ 'define f(*a[]) { auto b[]; b[0] = 3; return g(b[]) }; define g(*c[]) { c[0] = 9; return 1 }; f(d[]); d[0]', "1\n0\n" ],
		[ 'define f(*a[]) { a[0] = 1 }; define g() { auto b[]; x = f(b[]); return b[0] }; g()', "1\n" ],
		[ 'define f(*a[], *b[]) { a[0] = 1; b[0] = 2; return 0 }; f(c[], c[]); c[0]', "0\n2\n" ],
		[ 'define f(*a[], b[]) { a[0] = 1; return b[0] }; c[0] = 5; f(c[], c[]); c[0]', "5\n1\n" ],
		[ 'define f(a[], *b[]) { b[0] = 1; return a[0] }; c[0] = 5; f(c[], c[]); c[0]', "5\n1\n" ],
		[ 'define f(*a[]) { auto a; a = 2; return a + a[0] }; b[0] = 1; f(b[])', "3\n" ],

		# a reference and an array with the same name: the first one
		# listed wins, and an auto array wins over both
		[ 'define f(*a[], a[]) { a[0] = 5; return 0 }; b[0] = 1; c[0] = 1; f(b[], c[]); b[0]; c[0]', "0\n5\n1\n" ],
		[ 'define f(a[], *a[]) { a[0] = 5; return 0 }; b[0] = 1; c[0] = 1; f(b[], c[]); b[0]; c[0]', "0\n1\n1\n" ],
		[ 'define f(*a[]) { auto a[]; a[0] = 5; return 0 }; b[0] = 1; f(b[]); b[0]', "0\n1\n" ],

		[ 'define f(*a[]) { return 1 }; f(1)',       '', runtime_error($wrong_type), 3 ],
		[ 'define f(*a[]) { return 1 }; x = 1; f(x)', '', runtime_error($wrong_type), 3 ],
		[ 'define f(*a[]) { return 1 }; f(b[1])',    '', runtime_error($wrong_type), 3 ],
		[ 'define f(*a[]) { return 0 }; f(b[]+1)',   '', runtime_error($wrong_type), 3 ],
		[ 'define f(*a[]) { return 1 }; f(b[], c[])', '', runtime_error('wrong number of parameters; need 1, have 2'), 3 ],
		[ 'define f(*a[]) { return 1 }; f()',        '', runtime_error('wrong number of parameters; need 1, have 0'), 3 ],
		[ 'define f(*a[]) { return 1 }; f(*b[])',    '', parse_error('bad expression'), 2 ],
		[ 'define f(*a) { }',                        '', parse_error('var cannot be a reference: a'), 2 ],
		[ 'define f(*a[) { }',                       '', parse_error('bad function definition'), 2 ],
		[ 'define f(*1[]) { }',                      '', parse_error('bad function definition'), 2 ],
		[ 'define f(*) { }',                         '', parse_error('bad function definition'), 2 ],
		[ 'define f(**a[]) { }',                     '', parse_error('bad function definition'), 2 ],
		[ 'define f(*a[], *a[]) { }',                '', parse_error('function parameter or auto "a" already exists'), 2 ],
		[ 'define f(*a[], a[]) { }',                 '' ],
		[ 'define f(*a[], a) { }',                   '' ],
		[ 'define f(*a[]) { auto a[] }',             '' ],
		[ 'define f() { auto *a[] }',                '', parse_error('no auto variable found'), 2 ],
		],

	# a[] can be a whole argument, or the start of one, inside any
	# number of parentheses, but nowhere else
	[ 'array arguments',
		[ 'define f(x[]) { return 1 }; f((a[]))',               "1\n" ],
		[ 'define f(x[]) { return 1 }; f(((a[])))',             "1\n" ],
		[ 'define f(x[]) { return 1 }; define g(x) { return 1 }; g(f(a[]))', "1\n" ],
		[ 'define f(x[]) { return 1 }; f(a[] + 1)',             '', runtime_error($wrong_type), 3 ],
		[ 'define f(x[]) { return 1 }; f((a[]) + 1)',           '', runtime_error($wrong_type), 3 ],
		[ 'define f(x[]) { return 1 }; f(a[]$)',                '', runtime_error($wrong_type), 3 ],
		[ 'define f(x[]) { return 1 }; f(1 + a[])',             '', parse_error('bad expression'), 2 ],
		[ 'define f(x[]) { return 1 }; f(-a[])',                '', parse_error('bad expression'), 2 ],
		[ 'define f(x[]) { return 1 }; f(!a[])',                '', parse_error('bad expression'), 2 ],
		[ 'define f(x[]) { return 1 }; f(x = a[])',             '', parse_error('bad expression'), 2 ],
		[ 'define f(x[]) { return 1 }; f(++a[])',               '', parse_error('bad expression'), 2 ],
		[ 'define f(x, y[]) { return 1 }; f(1, 2 + a[])',       '', parse_error('bad expression'), 2 ],
		[ 'define f(x) { return x }; f(sqrt(a[]))',             '', parse_error('bad expression'), 2 ],
		[ 'define f(x[]) { return 1 }; f(a[]++)',               '', parse_error('bad token'), 2 ],
		[ 'define f(x) { return 1 }; f(a[] = 1)',               '', parse_error($bad_assignment), 2 ],
		[ 'define f(x[]) { return 1 }; f(a[] a[])',             '', parse_error('bad expression'), 2 ],
		],

	# length(I[]) is one more than the largest index used, even just to
	# read it, and at least 1
	[ 'length of arrays',
		[ 'length(a[])',                                        "1\n" ],
		[ 'a[0] = 1; length(a[])',                              "1\n" ],
		[ 'a[5] = 1; length(a[])',                              "6\n" ],
		[ 'a[5] = 1; a[2] = 0; length(a[])',                    "6\n" ],
		[ 'a[99] = 0; length(a[])',                             "100\n" ],
		[ 'a[50]; length(a[])',                                 "0\n51\n" ],
		[ 'x = a[50]; length(a[])',                             "51\n" ],
		[ 'a[3]++; length(a[])',                                "0\n4\n" ],
		[ 'x = 5; length(x[])',                                 "1\n" ],
		[ 'length(a[]) + 1',                                    "2\n" ],
		[ 'length((a[]))',                                      "1\n" ],
		[ 'length(a [ ])',                                      "1\n" ],
		[ 'x[length(a[])] = 2; x[1]',                           "2\n" ],
		[ 'print length(a[]), "\n"',                            "1\n" ],
		[ 'if (length(a[])) 4',                                 "4\n" ],
		[ 'length(a[]); a[1]',                                  "1\n0\n" ],
		[ 'define f(a[]) { return length(a[]) }; b[3] = 1; f(b[])',  "4\n" ],
		[ 'define f(*a[]) { return length(a[]) }; b[3] = 1; f(b[])', "4\n" ],
		[ 'define f(*a[]) { a[9] = 1 }; f(b[]); length(b[])',   "0\n10\n" ],
		[ 'define f() { auto a[]; return length(a[]) }; f()',   "1\n" ],
		[ 'define f() { auto a[]; a[4] = 1; return length(a[]) }; f()', "5\n" ],
		[ 'define f(a[]) { a[7] = 1; return length(a[]) }; b[2] = 1; f(b[]); length(b[])', "8\n3\n" ],
		[ 'define f(x[]) { return x[9] }; f(a[]); length(a[])', "0\n1\n" ],
		[ 'length(a[] + 1)',                                    '', runtime_error($wrong_type), 3 ],
		[ 'length((a[]) + 1)',                                  '', runtime_error($wrong_type), 3 ],
		[ 'length(a[]$)',                                       '', runtime_error($wrong_type), 3 ],
		[ 'length(1 + a[])',                                    '', parse_error('bad expression'), 2 ],
		[ 'length(-a[])',                                       '', parse_error('bad expression'), 2 ],
		[ 'length(sqrt(a[]))',                                  '', parse_error('bad expression'), 2 ],
		[ 'length(a[] a[])',                                    '', parse_error('bad expression'), 2 ],
		[ 'length(a[)',                                         '', parse_error('bad expression'), 2 ],
		[ 'length(a[], 1)',                                     '', parse_error('bad expression'), 2 ],
		[ 'length(*a[])',                                       '', parse_error('bad expression'), 2 ],
		[ 'length(a[]) + a[]',                                  '', parse_error('bad expression'), 2 ],
		[ 'length(a[]) = 1',                                    '', parse_error($bad_assignment), 2 ],
		[ 'length(a[])++',                                      '', parse_error($bad_assignment), 2 ],
		[ 'sqrt(a[])',                                          '', parse_error('bad expression'), 2 ],
		[ 'abs(a[])',                                           '', parse_error('bad expression'), 2 ],
		[ 'scale(a[])',                                         '', parse_error('bad expression'), 2 ],
		],

	[ 'definition errors',
		[ 'define',                         '', parse_error('bad function definition'), 2 ],
		[ 'define f',                       '', parse_error('bad function definition'), 2 ],
		[ 'define f(',                      '', parse_error('bad function definition'), 2 ],
		[ 'define f(x',                     '', parse_error('bad function definition'), 2 ],
		[ 'define f(1) { }',                '', parse_error('bad function definition'), 2 ],
		[ 'define f(x) 5',                  '', parse_error('bad token'), 2 ],
		[ 'define f(x, x) { }',             '', parse_error('function parameter or auto "x" already exists'), 2 ],
		[ 'define f(x) { auto x }',         '', parse_error('function parameter or auto "x" already exists'), 2 ],
		[ 'define f() { 1; auto a }',       '', parse_error('bad token'), 2 ],
		[ 'define f() { 1 2 }',             '', parse_error('bad expression'), 2 ],
		[ "define f() {\n1 +\n}",           '', parse_error( 'bad expression', 2 ), 2 ],
		[ 'define f() { break }',           '', parse_error('bad token'), 2 ],
		[ 'return 5',                       '', parse_error('bad token'), 2 ],
		[ '{ return 5 }',                   '', parse_error('bad token'), 2 ],
		[ '{ define f() { return 1 } }',    '', parse_error('block end cannot be found'), 2 ],
		[ 'define f() { define g() { } }',  '', parse_error('block end cannot be found'), 2 ],
		],
	);

run_tables( @tables );

# This is a deliberate difference from bc 6.7.6: after an error inside
# a function in interactive mode, that bc leaves the function's
# parameters and autos in place of the globals (x and y print 3 and 5
# here), which looks like a bug. bin/bc-experiment removes them.
subtest 'an error in a function removes its locals' => sub {
	plan skip_all => 'bc 6.7.6 leaves the locals in place after the error'
		if defined $ENV{BC_REFERENCE};
	check_bc(
		"define f(x) { auto y; y = 5; return 1/0 }\nx = 1; y = 2\nf(3)\nx; y\n",
		[ '-i' ],
		"1\n2\n",
		in_calls( 'Math', 'divide by 0', 'f' ),
		0,
		);
	};

# A change through an array reference stays, even when the function
# stops with an error, but a change to an array passed by value does
# not.
# With -g (global stacks), each function call, and each read(), keeps
# its own ibase, obase, and scale: whatever it sets goes back to the
# caller's values when it returns, even after an error. The return
# value prints after that, in the caller's obase.
subtest 'global stacks' => sub {
	my @cases = (
		# program                                                  with -g             without
		[ 'define f() { scale = 5; return 1/3 }; f(); scale',     ".33333\n0\n",      ".33333\n5\n" ],
		[ 'define f() { obase = 16; return 255 }; f(); obase',    "255\n10\n",        "FF\n10\n" ],
		[ 'define f() { obase = 16; 255 }; f(); obase',           "FF\n0\n10\n",      "FF\n0\n10\n" ],
		[ 'define f() { ibase = 16; return FF }; f(); ibase; FF', "255\n10\n165\n",   "255\n16\n255\n" ],
		[ 'define void f() { scale = 3 }; f(); scale',            "0\n",              "3\n" ],
		[ 'define f() { scale = 4; return g() }; define g() { return scale }; f(); scale',
			"4\n0\n", "4\n4\n" ],
		[ 'define f() { scale = 4; return g() }; define g() { scale = 9; return scale }; f(); scale',
			"9\n0\n", "9\n9\n" ],
		[ 'scale = 2; define f() { return scale }; f()',          "2\n",              "2\n" ],
		[ 'scale = 2; define f() { scale = 7; return 0 }; f(); scale', "0\n2\n",      "0\n7\n" ],
		[ 'define f(x) { scale = x; return 1/3 }; f(2); f(4); scale', ".33\n.3333\n0\n", ".33\n.3333\n4\n" ],
		[ 'x = 1; define f() { x = 2; return 0 }; f(); x',        "0\n2\n",           "0\n2\n" ],
		[ 'define f() { obase = 2; print 5, "\n"; return 0 }; f(); 5', "101\n0\n5\n", "101\n0\n101\n" ],
		[ 'obase = 16; define f() { obase = 10; return 255 }; f()', "FF\n",           "255\n" ],
		[ 'global_stacks(); define f() { return global_stacks() }; f()', "1\n1\n",    "0\n0\n" ],
		[ "x = read(); x; scale\nscale = 3",                      "3\n0\n",           "3\n3\n" ],
		[ "x = read(); ibase\nibase = 16",                        "10\n",             "16\n" ],
		[ "define f() { x = read(); return scale }\nf(); scale\nscale = 4", "0\n0\n", "4\n4\n" ],
		[ "define f() { scale = 5; return read() }\nf()\n1/3\nscale", ".33333\n0\n", ".33333\n5\n" ],
		);
	foreach my $case ( @cases ) {
		my( $input, $with, $without ) = @$case;
		check_bc( "$input\n", [ '-g' ], $with );
		check_bc( "$input\n", [ '--global-stacks' ], $with );
		check_bc( "$input\n", [], $without );
		}

	# the math library functions too
	check_bc( "scale = 5; s(1); scale\n", [ '-g', '-l' ], ".84147\n5\n" );
	check_bc( "define f() { scale = 3; return s(1) }; f(); scale\n", [ '-g', '-l' ], ".841\n20\n" );

	# and after an error
	check_bc( "define f() { scale = 5; return 1/0 }\nf()\nscale\n", [ '-g', '-i' ], "0\n",
		in_calls( 'Math', 'divide by 0', 'f' ), 0 );
	check_bc( "define f() { obase = 16; return 1/0 }\nf()\nobase\n255\n", [ '-g', '-i' ], "10\n255\n",
		in_calls( 'Math', 'divide by 0', 'f' ), 0 );
	};

subtest 'array references after an error' => sub {
	check_bc(
		"define f(*a[]) { a[0] = 8; return 1/0 }\nb[0] = 2\nf(b[])\nb[0]\n",
		[ '-i' ], "8\n", in_calls( 'Math', 'divide by 0', 'f' ), 0,
		);
	check_bc(
		"define f(a[]) { a[0] = 8; return 1/0 }\nb[0] = 2\nf(b[])\nb[0]\n",
		[ '-i' ], "2\n", in_calls( 'Math', 'divide by 0', 'f' ), 0,
		);
	};

done_testing();
