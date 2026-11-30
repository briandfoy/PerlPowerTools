use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';
require './t/bc-experiment/lib/harness.pl';

# The math library that -l loads: s, c, a, l, e, and j, with scale 20.
# The expected results come from /usr/bin/bc (Gavin D. Howard's bc
# 6.7.6), whose library is bc code in its gen/lib.bc. To check these
# cases against a real bc instead of bin/bc-experiment, set
# BC_REFERENCE to that program:
#
#	BC_REFERENCE=/usr/bin/bc prove t/bc-experiment/mathlib.t

delete $ENV{BC_DEBUG};
delete $ENV{BC_LINE_LENGTH};

my $program = 'bin/bc-experiment';

sanity_test($program);

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	};

my @tables = (
	[ 'scale',
		[ 'scale',                   "20\n" ],
		[ 'x = 4*a(1); scale(x)',    "20\n" ],
		],

	[ 'sine and cosine',
		[ 's(0)',                    "0\n" ],
		[ 's(1)',                    ".84147098480789650665\n" ],
		[ 's(-1)',                   "-.84147098480789650665\n" ],
		[ 's(3.14159)',              ".00000265358979323534\n" ],
		[ 's(100)',                  "-.50636564110975879365\n" ],
		[ 'scale=5; s(1)',           ".84147\n" ],
		[ 'c(0)',                    "1.00000000000000000000\n" ],
		[ 'c(1)',                    ".54030230586813971740\n" ],
		[ 'c(-2)',                   "-.41614683654714238699\n" ],
		[ 'scale=10; c(1)',          ".5403023058\n" ],
		],

	[ 'arctangent',
		[ 'a(0)',                    "0\n" ],
		[ 'a(1)',                    ".78539816339744830961\n" ],
		[ 'a(-1)',                   "-.78539816339744830961\n" ],
		[ 'a(.2)',                   ".19739555984988075837\n" ],
		[ 'a(.5)',                   ".46364760900080611621\n" ],
		[ 'a(10)',                   "1.47112767430373459185\n" ],
		[ 'a(1000)',                 "1.56979632712822975256\n" ],
		[ '4*a(1)',                  "3.14159265358979323844\n" ],
		[ 'scale=50; a(1)',          ".78539816339744830961566084581987572104929234984377\n" ],
		[ 'scale=70; a(1)',
			".7853981633974483096156608458198757210492923498437764552437361480769\\\n"
			. "541\n" ],
		],

	[ 'logarithm and exponential',
		[ 'l(1)',                    "0\n" ],
		[ 'l(2)',                    ".69314718055994530941\n" ],
		[ 'l(10)',                   "2.30258509299404568401\n" ],
		[ 'l(0.5)',                  "-.69314718055994530941\n" ],
		[ 'l(0.001)',                "-6.90775527898213705205\n" ],
		[ 'l(0)',                    "-99999999999999999999.00000000000000000000\n" ],
		[ 'l(-1)',                   "-99999999999999999999.00000000000000000000\n" ],
		[ 'scale=3; l(2)',           ".693\n" ],
		[ 'e(0)',                    "1.00000000000000000000\n" ],
		[ 'e(1)',                    "2.71828182845904523536\n" ],
		[ 'e(-1)',                   ".36787944117144232159\n" ],
		[ 'e(0.5)',                  "1.64872127070012814684\n" ],
		[ 'e(10)',                   "22026.46579480671651695790\n" ],
		[ 'e(-10)',                  ".00004539992976248485\n" ],
		[ 'scale=0; e(1)',           "2\n" ],
		[ 'scale=30; e(1)',          "2.718281828459045235360287471352\n" ],
		[ 'l(e(3))',                 "2.99999999999999999999\n" ],
		],

	[ 'Bessel',
		[ 'j(0,1)',                  ".76519768655796655144\n" ],
		[ 'j(1,1)',                  ".44005058574493351595\n" ],
		[ 'j(2,3.5)',                ".45862918419430748350\n" ],
		[ 'j(-1,2)',                 "-.57672480775687338720\n" ],
		[ 'j(-2,2)',                 ".35283402861563771915\n" ],
		[ 'j(1.9,1)',                ".44005058574493351595\n" ],
		],

	[ 'with ibase and obase',
		[ 'ibase=16; s(1)',          ".84147098480789650665\n" ],
		[ 'obase=16; e(1)',          "2.B7E151628AED2A6AB\n" ],
		],

	[ 'errors and redefinition',
		[ 's()',                     '', runtime_error('wrong number of parameters; need 1, have 0'), 3 ],
		[ 'c(0.1, 0.2) + c()',       '', runtime_error('wrong number of parameters; need 1, have 2'), 3 ],
		[ 'j(1)',                    '', runtime_error('wrong number of parameters; need 2, have 1'), 3 ],
		[ 'a[0] = 1; s(a[])',        '', runtime_error('variable or array element is the wrong type'), 3 ],
		[ 'define s(x) { return x }; s(5)', "5\n" ],
		],
	);

foreach my $table ( @tables ) {
	my( $label, @cases ) = @$table;
	subtest $label => sub {
		foreach my $case ( @cases ) {
			my( $input, $output, $error, $rc ) = @$case;
			check_bc( "$input\n", [ '-l' ], $output, $error, $rc );
			}
		};
	}

subtest 'without -l' => sub {
	check_bc( "s(1)\n", [], '', runtime_error('undefined function: s()'), 3 );
	check_bc( "scale\n", [], "0\n" );
	};

done_testing();
