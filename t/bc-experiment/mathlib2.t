use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';
require './t/bc-experiment/lib/harness.pl';

# The extended math library, which -l loads along with the standard
# one, except with -s or -w. Like bc's, its functions call each other
# by name, so a program can redefine them, and errors in them show
# them in the call stack. The expected results come from /usr/bin/bc
# (Gavin D. Howard's bc 6.7.6). To check these tables against a real
# bc instead of bin/bc-experiment, set BC_REFERENCE to that program:
#
#	BC_REFERENCE=/usr/bin/bc prove t/bc-experiment/mathlib2.t
#
# Not tested: p(-8, 1/3) and the like, where bc 6.7.6 takes the log of
# a negative number and then runs out of memory in e().

delete $ENV{BC_DEBUG};
delete $ENV{BC_LINE_LENGTH};
delete $ENV{POSIXLY_CORRECT};

my $program = 'bin/bc-experiment';

sanity_test($program);

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	};

# Each case is [ ARGS, PROGRAM, OUTPUT, ERROR, EXIT ].
my @cases = (
	[ [ '-l' ], "p(2,3); p(2,0.5); p(2,-0.5); p(0.5,2.5); p(9,0); p(0,3)",
		"8.00000000000000000000\n1.41421356237309504880\n.70710678118654752440\n.17677669529663688110\n1.00000000000000000000\n0\n" ],
	[ [ '-l' ], "scale=5; p(1.5,2.25); p(0.25,-1.5); p(10,0.1)",
		"2.49003\n7.99999\n1.25892\n" ],
	[ [ '-l' ], "p(0,-1)",
		"",
		"\nMath error: divide by 0\n    0: p()\n    1: (main)\n\n", 1 ],
	[ [ '-l' ], "r(1.2345,2); r(-1.2345,2); r(1.235,2); r(0,3); r(2.5,0); r(1.25,-1); r(7,2)",
		"1.23\n-1.23\n1.24\n0\n3\n1.3\n7.00\n" ],
	[ [ '-l' ], "ceil(1.231,2); ceil(-1.231,2); ceil(1.2,5); ceil(0,1); ceil(3.0001,0)",
		"1.24\n-1.24\n1.20000\n0\n4\n" ],
	[ [ '-l' ], "f(0); f(1); f(5); f(-5); f(5.9); f(20)",
		"1\n1\n120\n120\n120\n2432902008176640000\n" ],
	[ [ '-l' ], "max(3,4); max(4,3); min(3,4); min(-1,-2); max(1.5,1.50)",
		"4\n4\n3\n-2\n1.50\n" ],
	[ [ '-l' ], "perm(5,2); perm(5,5); perm(2,5); perm(10,0); comb(5,2); comb(10,3); comb(2,5); comb(5.5,2)",
		"20\n120\n0\n1\n10\n120\n0\n10\n" ],
	[ [ '-l' ], "fib(0); fib(1); fib(2); fib(10); fib(-10); fib(50)",
		"0\n1\n1\n55\n55\n12586269025\n" ],
	[ [ '-l' ], "log(8,2); log(100,10); log(2,8); l2(1024); l10(1000); l10(2)",
		"3.00000000000000000000\n2.00000000000000000000\n.33333333333333333333\n10.00000000000000000000\n3.00000000000000000000\n.30102999566398119521\n" ],
	[ [ '-l' ], "scale=5; log(8,2); l2(3); l10(7)",
		"3.00000\n1.58496\n.84509\n" ],
	[ [ '-l' ], "root(27,3); root(2,3); root(16,4); root(-27,3); root(5,1); root(0,5); root(9,2); cbrt(8); cbrt(-2)",
		"3.00000000000000000000\n1.25992104989487316476\n2.00000000000000000000\n-3.00000000000000000000\n5\n0\n3.00000000000000000000\n2.00000000000000000000\n-1.25992104989487316476\n" ],
	[ [ '-l' ], "root(-16,4)",
		"",
		"\nMath error: negative number\n    0: root()\n    1: (main)\n\n", 1 ],
	[ [ '-l' ], "root(5,0)",
		"",
		"\nMath error: divide by 0\n    0: root()\n    1: (main)\n\n", 1 ],
	[ [ '-l' ], "root(5,-2)",
		"",
		"\nMath error: negative number\n    0: root()\n    1: (main)\n\n", 1 ],
	[ [ '-l' ], "gcd(12,18); gcd(0,5); gcd(5,0); gcd(-12,18); gcd(17,5); lcm(4,6); lcm(0,0); lcm(0,5); lcm(-4,6)",
		"6\n5\n5\n6\n1\n12\n0\n0\n12\n" ],
	[ [ '-l' ], "pi(0); pi(1); pi(10); pi(50); pi(-3)",
		"3\n3.1\n3.1415926535\n3.14159265358979323846264338327950288419716939937510\n3.141\n" ],
	[ [ '-l' ], "tan(1); tan(0); tan(-1); t(0.5)",
		"1.55740772465490223050\n0\n-1.55740772465490223050\n.54630248984379051325\n" ],
	[ [ '-l' ], "l; tan(1); l",
		"0\n1.55740772465490223050\n20\n" ],
	[ [ '-l' ], "a2(1,1); a2(-1,-1); a2(1,0); a2(-1,0); a2(0,-1); a2(0,1); atan2(2,3)",
		".78539816339744830961\n-2.35619449019234492884\n1.57079632679489661923\n-1.57079632679489661923\n3.14159265358979323846\n0\n.58800260354756755124\n" ],
	[ [ '-l' ], "a2(0,0)",
		"",
		"\nMath error: divide by 0\n    0: a2()\n    1: (main)\n\n", 1 ],
	[ [ '-l' ], "sin(1); cos(1); atan(1); sin(-0.5)",
		".84147098480789650665\n.54030230586813971740\n.78539816339744830961\n-.47942553860420300027\n" ],
	[ [ '-l' ], "r2d(1); d2r(180); r2d(-3.14159); d2r(90)",
		"57.29577951308232087679\n3.14159265358979323846\n-179.99984796050428844334\n1.57079632679489661923\n" ],
	[ [ '-l' ], "ibase=16; r2d(1); d2r(B4)",
		"57.29577951308232087679\n3.14159265358979323846\n" ],
	[ [ '-l' ], "seed = 1; frand(5); frand(0); ifrand(3,2); i2rand(1,6); i2rand(6,1); i2rand(4,4); srand(5); srand(-5); brand(); brand()",
		".46421\n0\n2.62\n3\n5\n4\n-5\n5\n1\n0\n" ],
	[ [ '-l' ], "output(255,16); hex(255); binary(5); output(-10,2); output(1.5,16)",
		"FF\nFF\n101\n-1010\n1.8\n" ],
	[ [ '-l' ], "obase=16; output(255,10); 255",
		"255\nFF\n" ],
	[ [ '-l' ], "output(5,1); 5",
		"5e0\n5\n" ],
	[ [ '-l' ], "uint8(255); int8(-1); int8(127); int8(-128)",
		"11111111\nFF\n11111111\nFF\n01111111\n7F\n10000000\n80\n" ],
	[ [ '-l' ], "uint(300); int(-300); uint16(65535); int16(-1)",
		"00000001 00101100\n01 2C\n11111110 11010100\nFE D4\n11111111 11111111\nFF FF\n11111111 11111111\nFF FF\n" ],
	[ [ '-l' ], "uint32(4294967295); int32(-2147483648); uint64(1); int64(-1)",
		"11111111 11111111 11111111 11111111\nFF FF FF FF\n10000000 00000000 00000000 00000000\n80 00 00 00\n00000000 00000000 00000000 00000000 00000000 00000000 00000000 00000\\\n001\n00 00 00 00 00 00 00 01\n11111111 11111111 11111111 11111111 11111111 11111111 11111111 11111\\\n111\nFF FF FF FF FF FF FF FF\n" ],
	[ [ '-l' ], "uint8(256); uint8(-1); uint8(1.5); int8(128); int8(-129); int8(1.5)",
		"Error: 256 cannot fit into 1 unsigned byte(s).\nError: -1 is negative.\nError: 1.5 is not an integer.\nError: 128 cannot fit into 1 signed byte(s).\nError: -129 cannot fit into 1 signed byte(s).\nError: 1.5 is not an integer.\n" ],
	[ [ '-l' ], "plz(0.5); plz(-0.5); plz(5); plz(0); print \"\\n\"; plznl(0.25); pnlz(0.25); print \"\\n\"; pnlznl(-0.5)",
		"0.5-0.550\n0.25\n.25\n-.5\n" ],
	[ [ '-z', '-l' ], "plz(0.5); plz(-0.5); print \"\\n\"; pnlz(0.25); pnlz(-0.125); pnlz(3); print \"\\n\"; pnlznl(0.5)",
		"0.5-0.5\n.25-.1253\n.5\n" ],
	[ [ '-l' ], "ubytes(0); ubytes(255); ubytes(256); ubytes(300); ubytes(70000); ubytes(2^40); sbytes(127); sbytes(128); sbytes(-128); sbytes(-129)",
		"1\n1\n2\n2\n4\n8\n1\n2\n1\n2\n" ],
	[ [ '-l' ], "s2u(-1); s2u(-128); s2u(-129); s2un(-1,2); s2un(5,1); s2u(1.5)",
		"255\n128\n65407\n65535\n5\n1\n" ],
	[ [ '-l' ], "scale = 7; s2un(-128,1); scale",
		"128\n0\n" ],
	[ [ '-l' ], "band(12,10); bor(12,10); bxor(12,10); band(0,5); bor(0,5); bxor(5,5); band(-12,10.9)",
		"8\n14\n6\n0\n5\n0\n8\n" ],
	[ [ '-l' ], "bshl(1,4); bshl(3,0); bshr(16,2); bshr(17,2); bshl(-1.5,2.5)",
		"16\n3\n4\n4\n4\n" ],
	[ [ '-l' ], "bnot8(1); bnot16(1); bnot32(1); bnot64(1); bnot(1); bnot(255); bnot(256)",
		"254\n65534\n4294967294\n18446744073709551614\n254\n0\n65279\n" ],
	[ [ '-l' ], "brev8(1); brev16(1); brev32(3); brev64(1); brev(6)",
		"128\n32768\n3221225472\n9223372036854775808\n96\n" ],
	[ [ '-l' ], "brol(1,1); brol8(1,1); brol16(1,1); brol32(1,31); brol64(1,1); bror8(1,1); bror16(2,1); bror32(1,1); bror64(1,1)",
		"128\n2\n2\n2147483648\n2\n128\n1\n2147483648\n9223372036854775808\n" ],
	[ [ '-l' ], "broln(1,0,1); brorn(5,8,1); bmod8(300); bmod16(70000); bmod32(-5); bmod64(2^70); bmodn(1000,1)",
		"1\n5\n44\n4464\n5\n0\n232\n" ],
	[ [ '-l' ], "scale = 7; broln(5,0,1); scale",
		"5\n0\n" ],
	[ [ '-l' ], "bunrev(1); bunrev(6); bunrev(13)",
		"0\n1\n5\n" ],
	[ [ '-l' ], "define l(x) { return 1 }; log(8,2)",
		"1.00000000000000000000\n" ],
	[ [ '-l' ], "define a(x) { return 3 }; pi(5); a2(1,1)",
		"12.00000\n3.00000000000000000000\n" ],
	[ [ '-l' ], "define f(n) { return 2 }; perm(5,2); comb(5,2)",
		"1\n0\n" ],
	[ [ '-l' ], "define e(x) { return 1 }; p(2,0.5)",
		"1.00000000000000000000\n" ],
	[ [ '-l' ], "define ceil(x,p) { return 1 }; root(1000,3)",
		"10.00000000000000000000\n" ],
	[ [ '-l' ], "define output(x,b) { return 7 }; hex(255)",
		"7\n" ],
	[ [ '-l' ], "max(1,\"a\")",
		"",
		"\nRuntime error: variable or array element is the wrong type\n    0: max()\n    1: (main)\n\n", 3 ],
	[ [ '-l' ], "output(\"a\",16)",
		"a\n" ],
	[ [ '-l' ], "define x() { return f(-1) }; x()",
		"1\n" ],
	[ [ '-l' ], "bnotn(1,0)",
		"0\n" ],
	[ [ '-l' ], "broln(1,1,0)",
		"",
		"\nMath error: divide by 0\n    0: broln()\n    1: (main)\n\n", 1 ],
	[ [ '-g', '-l' ], "output(255,16); obase; scale=3; pi(5); scale",
		"FF\n10\n3.14159\n3\n" ],
	[ [ '-l' ], "log(0,2)",
		"-14426950408889634073599246810018921374265.01964302164603717234\n" ],
	[ [ '-l' ], "log(2,0)",
		"0\n" ],
	);

subtest 'extended math library' => sub {
	foreach my $case ( @cases ) {
		my( $args, $input, $output, $error, $rc ) = @$case;
		check_bc( "$input\n", $args, $output, $error, $rc );
		}
	};

subtest 'not with -s or -w' => sub {
	foreach my $option ( qw(-s -w) ) {
		check_bc( "p(2,3)\n", [ '-l', $option ], '',
			"\nRuntime error: undefined function: p()\n    0: (main)\n\n", 3 );
		}
	};

subtest 'only with -l' => sub {
	check_bc( "p(2,3)\n", [], '',
		"\nRuntime error: undefined function: p()\n    0: (main)\n\n", 3 );
	};

# In the standard library, c() calls a() and s() by name too, and s()
# calls a(), and calls itself for a negative number
subtest 'c() and s() call by name' => sub {
	my @cases = (
		[ 'define a(x) { print "a\n"; return 3 }; s(1)', "a\n.84147098480789650665\n" ],
		[ 'define a(x) { return 3 }; s(10); s(-10)',  ".90929742682568169539\n-.90929742682568169539\n" ],
		[ "define a(x) { print \"a scale=\", scale, \"\\n\"; return 0 }\nc(1)",
			"a scale=24\na scale=28\n",
			"\nMath error: divide by 0\n    0: s()\n    1: c()\n    2: (main)\n\n", 1 ],
		[ "define a(x) { print \"a scale=\", scale, \"\\n\"; return 0 }\nc(-1)",
			"a scale=24\na scale=28\n",
			"\nMath error: divide by 0\n    0: s()\n    1: s()\n    2: c()\n    3: (main)\n\n", 1 ],
		[ "define s(x) { print \"s(\", x, \") \"; return 1 }\nc(1)",
			"s(2.570796326794896619231320) 1.00000000000000000000\n" ],
		[ 'define s(x) { return 3 }; c(1)',           "3.00000000000000000000\n" ],
		[ 'define a(x) { return 3 }; c(1)',           "-.95892427466313846889\n" ],
		[ "define s(x) { return ibase }\nibase=16\nc(1)", "10.00000000000000000000\n" ],
		[ "define s(x) { return scale }\nc(1)\nscale=5\nc(1)", "24.00000000000000000000\n6.00000\n" ],
		[ 'define a(x) { return scale }; c(0)',       "-.76825451653115074006\n" ],
		);
	foreach my $case ( @cases ) {
		my( $input, $output, $error, $rc ) = @$case;
		check_bc( "$input\n", [ '-l' ], $output, $error, $rc );
		}
	};

done_testing();
