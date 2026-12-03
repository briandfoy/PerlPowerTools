use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';
require './t/bc-experiment/lib/harness.pl';

# -s (standard mode) makes each extension to POSIX bc a parse error,
# and -w makes each one a warning instead. The expected results come
# from /usr/bin/bc (Gavin D. Howard's bc 6.7.6). To check this table
# against a real bc instead of bin/bc-experiment, set BC_REFERENCE to
# that program:
#
#	BC_REFERENCE=/usr/bin/bc prove t/bc-experiment/standard.t

delete $ENV{BC_DEBUG};
delete $ENV{BC_LINE_LENGTH};
delete $ENV{POSIXLY_CORRECT};

my $program = 'bin/bc-experiment';

sanity_test($program);

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	};

my %message = (
	name     => 'POSIX does not allow names longer than 1 character: %s',
	comment  => q(POSIX does not allow '#' script comments),
	keyword  => 'POSIX does not allow the following keyword: %s',
	period   => q(POSIX does not allow a period ('.') as a shortcut for the last result),
	operator => 'POSIX does not allow the following operator: %s',
	compare  => 'POSIX does not allow comparison operators outside if statements or loops',
	for      => 'POSIX requires all 3 parts of a for loop to be non-empty',
	return   => 'POSIX requires parentheses around return expressions',
	brace    => 'POSIX requires the left brace be on the same line as the function header',
	reference => q(POSIX does not allow array references as function parameters),
	exponent => 'POSIX does not allow exponential notation',
	);

sub posix {
	my( $kind, $arg ) = @_;
	return sprintf $message{$kind}, defined $arg ? $arg : ();
	}

sub warning {
	my( $text, $line ) = @_;
	$line = 1 unless defined $line;
	return "\nWarning: $text\n    <stdin>:$line\n\n";
	}

subtest 'standard mode errors' => sub {
	my @cases = (
		[ 'ab = 1; ab',                          posix( name => 'ab' ) ],
		[ 'define ab() { return (1) }',          posix( name => 'ab' ) ],
		[ 'define f() { auto ab; return (1) }',  posix( name => 'ab' ) ],
		[ '1 # c',                               posix('comment') ],
		[ 'if (1) 2 else 3',                     posix( keyword => 'else' ) ],
		[ 'for (i=0;i<2;i++) continue',          posix( keyword => 'continue' ) ],
		[ 'halt',                                posix( keyword => 'halt' ) ],
		[ 'last',                                posix( keyword => 'last' ) ],
		[ 'print 1',                             posix( keyword => 'print' ) ],
		[ 'read()',                              posix( keyword => 'read' ) ],
		[ 'limits',                              posix( keyword => 'limits' ) ],
		[ 'abs(-3)',                             posix( keyword => 'abs' ) ],
		[ 'maxibase()',                          posix( keyword => 'maxibase' ) ],
		[ 'line_length()',                       posix( keyword => 'line_length' ) ],
		[ 'modexp(2, 3, 5)',                     posix( keyword => 'modexp' ) ],
		[ 'divmod(7, 2, r[])',                   posix( keyword => 'divmod' ) ],
		[ '.',                                   posix('period') ],
		[ '!1',                                  posix( operator => '!' ) ],
		[ '1 && 1',                              posix( operator => '&&' ) ],
		[ '1 || 0',                              posix( operator => '||' ) ],
		[ 'x = 1 < 2',                           posix('compare') ],
		[ '1 < 2',                               posix('compare') ],
		[ 'for (i = (1 < 2); i < 3; i++) i',     posix('compare') ],
		[ 'for (i = 0; i < 2; i = (i < 5) + i) i', posix('compare') ],
		[ 'for (;;) break',                      posix('for') ],
		[ 'for (i=0;;i++) break',                posix('for') ],
		[ 'define f() { return 1 }',             posix('return') ],
		[ "define f()\n{ return (1) }",          posix('brace') ],
		[ q(define f(*a[]) { return (1) }),         posix(q(reference)) ],
		[ q(define void f() { }),                   posix( name => q(void) ) ],
		[ "1 # c\n2",                            posix('comment') ],
		);
	foreach my $case ( @cases ) {
		my( $input, $text ) = @$case;
		check_bc( "$input\n", [ '-s' ], '', parse_error($text), 2 );
		}
	};

subtest 'allowed in standard mode' => sub {
	my @cases = (
		[ '1+2',                                 "3\n" ],
		[ 'x[0]=1; x[0]',                        "1\n" ],
		[ 'define f() { return }; f()',          "0\n" ],
		[ 'define f() { return () }; f()',       "0\n" ],
		[ 'define f() { return (1) }; f()',      "1\n" ],
		[ 'define f(x[]) { return (x[0]) }',     '' ],
		[ 'if (1 < 2) 3',                        "3\n" ],
		[ 'if ((1 < 2) + 1) 3',                  "3\n" ],
		[ 'while (x < 2) x = x + 1; x',          "2\n" ],
		[ 'for (i = 0; i < 2; i++) i',           "0\n1\n" ],
		[ 'x = 1; if (x == 1) 2',                "2\n" ],
		[ 'scale(1.5); length(12); sqrt(4)',     "1\n2\n2\n" ],
		[ 'x = 3; x++; -5; 2^-1',                "3\n-5\n0\n" ],
		[ '"str"',                               'str' ],
		[ 'if (1) { 2 }',                        "2\n" ],
		[ 'ibase = 16; FF',                      "255\n" ],
		[ 'quit',                                '' ],

		# bc 6.7.6 does not check these extensions
		[ '1.5$',                                "1\n" ],
		[ '1@2',                                 "1.00\n" ],
		[ '1<<2; 1>>2',                          "100\n.01\n" ],
		[ 'x<<=2; x>>=2; x@=2; x',               "0\n" ],
		[ q(length(a[])),                           "1\n" ],
		);
	foreach my $case ( @cases ) {
		my( $input, $output ) = @$case;
		check_bc( "$input\n", [ '-s' ], $output );
		}
	};

subtest 'warnings' => sub {
	my @cases = (
		[ 'ab = 1; ab',                 "1\n",
			warning( posix( name => 'ab' ) ) x 2 ],
		[ '1 # c',                      "1\n",  warning( posix('comment') ) ],
		[ 'if (1) 2 else 3',            "2\n",  warning( posix( keyword => 'else' ) ) ],
		[ '!1',                         "0\n",  warning( posix( operator => '!' ) ) ],
		[ 'abs(-3)',                    "3\n",  warning( posix( keyword => 'abs' ) ) ],
		[ 'maxibase()',                 "36\n", warning( posix( keyword => 'maxibase' ) ) ],
		[ 'modexp(2, 3, 5)',            "3\n",  warning( posix( keyword => 'modexp' ) ) ],
		[ '1e2',                        "100\n", warning( posix('exponent') ) ],
		[ 'x = 1.5e-1; x',              ".15\n", warning( posix('exponent') ) ],
		[ 'divmod(7, 2, r[])',          "3\n",  warning( posix( keyword => 'divmod' ) ) ],
		[ '1 < 2',                      "1\n",  warning( posix('compare') ) ],
		[ 'for (;;) break',             '',     warning( posix('for') ) x 3 ],
		[ 'for (i=0;;i++) break',       '',     warning( posix('for') ) ],
		[ 'for (;i<1;) i++',            "0\n",  warning( posix('for') ) x 2 ],
		[ 'ab = 2; cd = 3; ab + cd',    "5\n",
			join '', map { warning( posix( name => $_ ) ) } qw(ab cd ab cd) ],
		[ 'print ab',                   '0',
			warning( posix( keyword => 'print' ) ) . warning( posix( name => 'ab' ) ) ],
		[ 'define f() { return 1 }; f()', "1\n", warning( posix('return') ) ],
		[ 'last; last',                 "0\n0\n", warning( posix( keyword => 'last' ) ) x 2 ],
		[ "xy = 1\nxy",                 "1\n",
			warning( posix( name => 'xy' ), 1 ) . warning( posix( name => 'xy' ), 2 ) ],
		[ "if (1) 2\nelse 3",           "2\n",  warning( posix( keyword => 'else' ), 2 ) ],
		[ "{ ab = 1\n# c\nab }",        "1\n",
			warning( posix( name => 'ab' ), 1 ) . warning( posix('comment'), 2 )
			. warning( posix( name => 'ab' ), 3 ) ],
		[ "define f()\n{ return (1) }\nf()", "1\n", warning( posix('brace'), 1 ) ],
		[ q(define f(*a[]) { return (1) }), q(), warning( posix(q(reference)) ) ],
		[ "define ab()\n{ return 1 }",  '',
			warning( posix( name => 'ab' ), 1 ) . warning( posix('brace'), 1 )
			. warning( posix('return'), 2 ) ],
		);
	foreach my $case ( @cases ) {
		my( $input, $output, $error ) = @$case;
		check_bc( "$input\n", [ '-w' ], $output, $error, 0 );
		}
	};

# bc warns about a return without parentheses after it has parsed the
# expression, and the token after it, so other warnings come first.
subtest 'exponential notation in standard mode' => sub {
	check_bc( "1e2\n", [ '-s' ], '', parse_error( posix('exponent') ), 2 );
	check_bc( "x = 1e2; x\n", [ '-s' ], '', parse_error( posix('exponent') ), 2 );
	};

# -s and -w turn off scientific and engineering notation, so obase
# has to be at least 2, even with -O.
subtest 'no obase 0 or 1 with -s or -w' => sub {
	my $bad = "\nRuntime error: bad obase: must be [2, 1000000000]\n";
	foreach my $option ( qw(-s -w) ) {
		foreach my $obase ( 0, 1 ) {
			check_bc( "obase=$obase; 5\n", [ $option ], '', "$bad    0: (main)\n\n", 3 );
			check_bc( "1\n", [ $option, '-O', $obase ], '', "$bad\n", 3 );
			check_bc( "1\n", [ '-O', $obase, $option ], '', "$bad\n", 3 );
			}
		}
	check_bc( "obase\n", [ '-s', '-O', 2 ], "10\n" );
	check_bc( "obase=2; 5\n", [ '-s' ], "101\n" );
	};

subtest 'the order of return warnings' => sub {
	my @cases = (
		[ 'define f() { return ab }',      warning( posix( name => 'ab' ) ) ],
		[ 'define f() { return !1 }',      warning( posix( operator => '!' ) ) ],
		[ "define f() { return 1 # c\n}",  warning( posix('comment') ) ],
		[ 'define f() { return ab + cd }',
			warning( posix( name => 'ab' ) ) . warning( posix( name => 'cd' ) ) ],
		);
	foreach my $case ( @cases ) {
		my( $input, $before ) = @$case;
		check_bc( "$input\n", [ '-w' ], '', $before . warning( posix('return') ), 0 );
		}
	check_bc( "define f() { return (ab) }\n", [ '-w' ], '', warning( posix( name => 'ab' ) ), 0 );
	};

# The line that read() reads gets the same checks.
subtest 'warnings in a line that read() reads' => sub {
	check_bc( "x = read()\nab + 1\n", [ '-w' ], '',
		warning( posix( keyword => 'read' ) ) . warning( posix( name => 'ab' ) ), 0 );
	};

# void is special only when extensions are allowed, so -w warns about
# the long name and then define void f() is a bad definition.
subtest 'no void functions with -w' => sub {
	check_bc( "define void f() { }\n", [ '-w' ], '',
		warning( posix( name => 'void' ) ) . parse_error('bad function definition'), 2 );
	};

subtest '-s wins over -w, and POSIXLY_CORRECT means -s' => sub {
	my $error = parse_error( posix( name => 'xy' ) );
	check_bc( "xy = 1\n", [ '-s', '-w' ], '', $error, 2 );
	check_bc( "xy = 1\n", [ '-w', '-s' ], '', $error, 2 );

	local $ENV{POSIXLY_CORRECT} = 1;
	check_bc( "xy = 1\n", [], '', $error, 2 );
	};

done_testing();
