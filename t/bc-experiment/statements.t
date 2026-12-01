use strict;
use warnings;

use File::Spec::Functions qw(catfile);
use Test::More;

require './t/lib/common.pl';
require './t/bc-experiment/lib/harness.pl';

# Statements: blocks, if and else, while, for, break, quit, strings,
# print, and comments, including statements that span lines. Each
# case runs a bc program from standard input. The expected results
# come from /usr/bin/bc (Gavin D. Howard's bc 6.7.6). To check this
# table against a real bc instead of bin/bc-experiment, set
# BC_REFERENCE to that program:
#
#	BC_REFERENCE=/usr/bin/bc prove t/bc-experiment/statements.t

delete $ENV{BC_DEBUG};
delete $ENV{BC_LINE_LENGTH};

my $program = 'bin/bc-experiment';
my $dir     = catfile( qw(t data bc-experiment) );

sanity_test($program);

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	};

# What the limits statement prints, the same as bc 6.7.6 on a 64-bit
# machine
my $limits = <<'LIMITS';
BC_LONG_BIT      = 64
BC_BASE_DIGS     = 9
BC_BASE_POW      = 1000000000
BC_OVERFLOW_MAX  = 18446744073709551615

BC_BASE_MAX      = 1000000000
BC_DIM_MAX       = 18446744073709551614
BC_SCALE_MAX     = 18446744073709551614
BC_STRING_MAX    = 18446744073709551614
BC_NAME_MAX      = 18446744073709551614
BC_NUM_MAX       = 18446744073709551614
BC_RAND_MAX      = 18446744073709551615
MAX Exponent     = 18446744073709551615
Number of vars   = 18446744073709551614
LIMITS

my @tables = (
	# limits prints when it is parsed, once, even where it would never
	# run, and before the statement it is in runs
	[ 'limits',
		[ 'limits',                                $limits ],
		[ '1; limits; 2',                          "1\n${limits}2\n" ],
		[ 'if (0) limits',                         $limits ],
		[ '{ 1; limits }',                         "${limits}1\n" ],
		[ "{ limits\n1 }",                         "${limits}1\n" ],
		[ "1\n{ 2; limits\n3 }",                   "1\n${limits}2\n3\n" ],
		[ 'for (i=0;i<2;i++) limits',              $limits ],
		[ 'define f() { limits }; f()',            "${limits}0\n" ],
		[ '5; limits; last',                       "5\n${limits}5\n" ],
		[ "if (1) 2\nlimits",                      "2\n$limits" ],
		[ '{ limits; quit }',                      $limits ],
		[ 'limits; 1/0',                           $limits, math_error('divide by 0'), 1 ],
		[ '{ 1/0; limits }',                       $limits, math_error('divide by 0'), 1 ],
		[ 'limits 5',                              $limits, parse_error('bad token'), 2 ],
		[ '{ limits; 1 + }',                       $limits, parse_error('bad expression'), 2 ],
		[ 'x = limits',                            '', parse_error('bad expression'), 2 ],
		],

	[ 'blocks',
		[ '{ 1; 2 }',             "1\n2\n" ],
		[ "{ 1\n2 }",             "1\n2\n" ],
		[ "{\n1\n}",              "1\n" ],
		[ '{ }',                  '' ],
		[ '{ ; }',                '' ],
		[ "{ 1 \\\n+ 2 }",        "3\n" ],
		[ '{ 1; 2/0; 3 }; 4',     "1\n", math_error('divide by 0'), 1 ],
		[ "{\n1/0\n}",            '', math_error('divide by 0'), 1 ],
		[ "{\n1 +\n}",            '', parse_error( 'bad expression', 2 ), 2 ],
		[ '{ 1 2 }',              '', parse_error('bad expression'), 2 ],
		[ '{ 1 } 2',              '', parse_error('bad token'), 2 ],
		[ '}',                    '', parse_error('bad token'), 2 ],
		[ "1\n{ 2\n3",            "1\n", parse_error( 'block end cannot be found', 4 ), 2 ],
		],

	[ 'if and else',
		[ 'if (1) 2',                       "2\n" ],
		[ 'if (0) 2',                       '' ],
		[ 'if (1) 2 else 3',                "2\n" ],
		[ 'if (0) 2 else 3',                "3\n" ],
		[ "if (0) 2\nelse 3",               "3\n" ],
		[ "if (0) 2\n\nelse 3",             "3\n" ],
		[ "if (0) 2 else\n3",               "3\n" ],
		[ "if (0)\n2",                      '' ],
		[ 'if (1) 2; 4',                    "2\n4\n" ],
		[ 'if (0) 2; else 3',               "3\n" ],
		[ 'if (0) { 2 } else { 3 }',        "3\n" ],
		[ "if (1) {\n2\n} else {\n3\n}",    "2\n" ],
		[ 'if (1) "a" else "b"',            'a' ],
		[ "1\nif (0) 2\n3",                 "1\n3\n" ],
		[ 'x = 1; if (x == 1) print "one\n"', "one\n" ],
		[ 'if (0) 2 else',                  '' ],
		[ 'if (0) ; 2',                     '' ],
		[ 'if (1) ; 2',                     "2\n" ],
		[ "if (0) ;\n2",                    '' ],
		[ 'if (0) 2 else ; 3',              "3\n" ],
		[ 'if 1',                           '', parse_error('bad token'), 2 ],
		[ 'if (1',                          '', parse_error( 'bad token', 2 ), 2 ],
		[ 'if ()',                          '', parse_error('empty expression'), 2 ],
		[ 'if (1 2) 3',                     '', parse_error('bad expression'), 2 ],
		[ 'if (0) 2 4',                     '', parse_error('bad expression'), 2 ],
		[ 'if (1) 2 else 3 else 4',         '', parse_error('bad expression'), 2 ],
		[ 'if (1) { 2 } 3',                 '', parse_error('bad token'), 2 ],
		[ 'else 3',                         '', parse_error('bad token'), 2 ],
		],

	[ 'while',
		[ 'x = 3; while (x) x--',           "3\n2\n1\n" ],
		[ "x = 3; while (x)\nx--",          "3\n2\n1\n" ],
		[ 'while (x < 3) x = x + 1; x',     "3\n" ],
		[ 'while (0) { }',                  '' ],
		[ 'while (0) ; 5',                  '' ],
		[ 'x=2; while (x) ;; x--',          "2\n1\n" ],
		[ 'while (1) { break }; 7',         "7\n" ],
		[ 'v=5; while (v--) { print v }; print "\n"', "43210\n" ],
		[ 'while (1) { 1/0 }; 5',           '', math_error('divide by 0'), 1 ],
		[ 'while ()',                       '', parse_error('empty expression'), 2 ],
		[ 'while (1',                       '', parse_error( 'bad token', 2 ), 2 ],
		[ 'while (0) else 3',               '', parse_error('bad token'), 2 ],
		],

	[ 'for',
		[ 'for (i = 0; i < 3; i++) i',               "0\n1\n2\n" ],
		[ "for (i = 0; i < 3; i++)\ni",              "0\n1\n2\n" ],
		[ 'for (i=0; i<2; i++) { i }',               "0\n1\n" ],
		[ 'for (;;) break',                          '' ],
		[ 'for (i=0;;i++) if (i > 2) break; i',      "3\n" ],
		[ 'for (i=0; i<3; i++) ; i',                 "0\n1\n2\n" ],
		[ "for (i=0; i<3; i++) ;\ni",                "0\n1\n2\n" ],
		[ 'for ( v=0; v<5; v++) { print v; if (v>2) break }; print "\n"', "0123\n" ],
		[ 'for (i=0; i<2; i++) for (j=0; j<2; j++) { if (j) break; print i, j, "\n" }', "00\n10\n" ],
		[ "for (i = 0;\ni < 3; i++) i",              '', parse_error( 'bad expression', 2 ), 2 ],
		[ 'for (i=0 i<3; i++) i',                    '', parse_error('bad expression'), 2 ],
		[ 'for (i=0; i<3; i++',                      '', parse_error( 'bad token', 2 ), 2 ],
		[ 'for (;;',                                 '', parse_error( 'bad expression', 2 ), 2 ],
		[ 'for i',                                   '', parse_error('bad token'), 2 ],
		],

	[ 'break and quit',
		[ 'break',                                '', parse_error('bad token'), 2 ],
		[ '{ break }',                            '', parse_error('bad token'), 2 ],
		[ 'for (i = 0; i < 3; ++i) i; quit',      "0\n1\n2\n" ],
		[ '{ 1; quit }',                          '' ],
		[ 'if (0) quit; 5',                       '' ],
		[ '1; quit; 2',                           "1\n" ],
		[ 'quit; 1/0',                            '' ],
		[ 'quit 5',                               '' ],
		[ 'x = quit',                             '', parse_error('bad expression'), 2 ],
		],

	[ 'halt',
		[ 'halt',                                                  '' ],
		[ '1; halt; 2',                                            "1\n" ],
		[ 'if (0) halt; 5',                                        "5\n" ],
		[ 'if (1) halt; 5',                                        '' ],
		[ '{ 1; halt; 2 }',                                        "1\n" ],
		[ 'for (i = 0; i < 5; i++) { if (i == 2) halt; i }',       "0\n1\n" ],
		[ 'define f() { 1; halt; 2 }; f(); 3',                     "1\n" ],
		[ 'define f() { if (0) halt; return 7 }; f()',             "7\n" ],
		[ 'halt; 1/0',                                             '' ],
		[ "1\nhalt\n2",                                            "1\n" ],
		[ 'while (1) halt',                                        '' ],
		[ 'print "a"; halt',                                       'a' ],
		[ 'halt 5',                                    '', parse_error('bad token'), 2 ],
		[ 'x = halt',                                  '', parse_error('bad expression'), 2 ],
		],

	[ 'continue',
		[ 'for (i = 0; i < 5; i++) { if (i == 2) continue; i }',        "0\n1\n3\n4\n" ],
		[ 'i = 0; while (i < 5) { i++; if (i == 2) continue; i }',     "0\n1\n1\n2\n3\n3\n4\n4\n5\n" ],
		[ 'for (i = 0; i < 3; i++) { continue; i }',                    '' ],
		[ 'for (i = 0; i < 3; i++) continue; i',                        "3\n" ],
		[ 'for (i = 0; i < 2; i++) for (j = 0; j < 3; j++) { if (j == 1) continue; print i, j, "\n" }',
			"00\n02\n10\n12\n" ],
		[ 'for (i = 0; i < 4; i++) { if (i == 1) continue; if (i == 3) break; i }', "0\n2\n" ],
		[ 'for (;;) { i++; if (i < 3) continue; break }; i',            "0\n1\n2\n3\n" ],
		[ 'define f() { auto i; for (i = 0; i < 4; i++) { if (i % 2) continue; i }; return 9 }; f()',
			"0\n2\n9\n" ],
		[ 'continue',                                  '', parse_error('bad token'), 2 ],
		[ '{ continue }',                              '', parse_error('bad token'), 2 ],
		[ 'if (1) continue',                           '', parse_error('bad token'), 2 ],
		[ 'define f() { continue }',                   '', parse_error('bad token'), 2 ],
		[ 'for (i = 0; i < 3; i++) { continue 5 }',    '', parse_error('bad token'), 2 ],
		[ 'x = continue',                              '', parse_error('bad expression'), 2 ],
		],

	[ 'strings',
		[ '"a string"',           'a string' ],
		[ '"a\nb"',               'a\nb' ],
		[ "\"a\nb\"",             "a\nb" ],
		[ '"str"; 5',             "str5\n" ],
		[ '""',                   '' ],
		[ '{ "a"; "b" }',         'ab' ],
		[ '"abc',                 '', parse_error('string end cannot be found'), 2 ],
		[ "\"abc\ndef",           '', parse_error('string end cannot be found'), 2 ],
		[ '"x" + 1',              '', parse_error('bad token'), 2 ],
		[ '"a" "b"',              '', parse_error('bad token'), 2 ],
		[ '"a" 5',                '', parse_error('bad token'), 2 ],
		],

	[ 'print',
		[ 'print "1+2", " is ", 1+2, "\n"',      "1+2 is 3\n" ],
		[ 'print "[\a\b\\\\\e\f\n\q\r\t\z]"',    "[\a\b\\\\\f\n\"\r\t\\z]" ],
		[ 'print 1',                             '1' ],
		[ 'print -5, .5, 0',                     '-5.50' ],
		[ "print \"a\"\n\"b\"",                  'ab' ],
		[ 'x = 3; print x, "\n"',                "3\n" ],
		[ 'print (1), "\n"',                     "1\n" ],
		[ 'print ""',                            '' ],
		[ 'print "a" ; 5',                       "a5\n" ],
		[ 'print',                               '', parse_error('bad print or stream statement'), 2 ],
		[ 'print 1,',                            '', parse_error( 'bad expression', 2 ), 2 ],
		[ "print \"a\",\n\"b\", \"\\n\"",        '', parse_error( 'bad expression', 2 ), 2 ],
		[ 'print ,1',                            '', parse_error('bad expression'), 2 ],
		[ 'print "x" 5',                         '', parse_error('bad token'), 2 ],
		[ 'print 1 2',                           '', parse_error('bad expression'), 2 ],
		[ '{ print "a"; print "b"; print "\n" }', "ab\n" ],
		],

	[ 'comments',
		[ '1 /* c */ + 2',            "3\n" ],
		[ "1 /* multi\nline */ + 2",  "3\n" ],
		[ '/* a */ /* b */ 5',        "5\n" ],
		[ '1 /* c */',                "1\n" ],
		[ '/**/5',                    "5\n" ],
		[ '/* unterminated',          '', parse_error('comment end cannot be found'), 2 ],
		[ "1\n/* abc\ndef",           "1\n", parse_error( 'comment end cannot be found', 2 ), 2 ],
		],

	[ 'line comments',
		[ '1 # comment',                  "1\n" ],
		[ '# only a comment',             '' ],
		[ '#',                            '' ],
		[ "1 #c\n2",                      "1\n2\n" ],
		[ '1;# c',                        "1\n" ],
		[ "x = 5 # set x\nx",             "5\n" ],
		[ "{ 1 # c\n2 }",                 "1\n2\n" ],
		[ "if (0) 1 # c\nelse 2",         "2\n" ],
		[ "define f() { # c\nreturn 3 }\nf()", "3\n" ],
		[ '"a # b"',                      'a # b' ],
		[ 'print "#\n"',                  "#\n" ],
		[ '1 /* # */ + 2',                "3\n" ],
		[ "# /* not a block\n3",          "3\n" ],
		[ "1 + # c\n2",                   '', parse_error('bad expression'), 2 ],
		[ "1 # c \\\n+ 2",                "1\n", parse_error( 'bad token', 2 ), 2 ],
		],
	);

run_tables( @tables );

# bc runs a statement only after it reads the token after it. If that
# token is bad, the statement does not run. A file is read all at
# once, but standard input and -e text a line at a time, so the next
# token might be on a line that has not arrived yet; then the
# statement runs first.
# With -i, an error makes bc reset: it skips the rest of the code that
# is waiting to run, even the rest of the line, a block, or a loop, and
# goes on with the next line. An if waits for a possible else, so the
# line after it goes too.
subtest 'reset after an error' => sub {
	my @cases = (
		[ "1/0; 5\n6",
			"6\n",
			"\nMath error: divide by 0\n    0: (main)\n\n" ],
		[ "x = 1; 1/0; x = 2\nx",
			"1\n",
			"\nMath error: divide by 0\n    0: (main)\n\n" ],
		[ "{ 1; 1/0; 2 }\n3",
			"1\n3\n",
			"\nMath error: divide by 0\n    0: (main)\n\n" ],
		[ "define f() { 1; 1/0; 2 }\nf(); 4\n5",
			"1\n5\n",
			"\nMath error: divide by 0\n    0: f()\n    1: (main)\n\n" ],
		[ "if (1) { 1/0; 7 }\n8",
			"",
			"\nMath error: divide by 0\n    0: (main)\n\n" ],
		[ "for (i = 0; i < 3; i++) { i; if (i == 1) 1/0 }\n9",
			"0\n1\n9\n",
			"\nMath error: divide by 0\n    0: (main)\n\n" ],
		[ "while (1) { 1/0 }\n10",
			"10\n",
			"\nMath error: divide by 0\n    0: (main)\n\n" ],
		[ "a = 5; ibase = 1; a\na",
			"5\n",
			"\nRuntime error: bad ibase: must be [2, 36]\n    0: (main)\n\n" ],
		);
	foreach my $case ( @cases ) {
		my( $input, $output, $error ) = @$case;
		check_bc( "$input\n", [ '-i' ], $output, $error, 0 );
		}
	};

subtest 'when statements run' => sub {
	check_bc( "5; _\n",                 [], '',     parse_error(q(bad character '_')), 2 );
	check_bc( "5\n_\n",                 [], "5\n",  parse_error( q(bad character '_'), 2 ), 2 );
	check_bc( "5; \"abc\ndef\"\n6\n",   [], "5\nabc\ndef6\n" );
	check_bc( "5; /* abc\ndef */ 6\n",  [], "5\n6\n" );
	check_bc( "5; {\n6 }\n",            [], "5\n6\n" );

	check_bc( '', [ '-e', '5; _' ],  '',
		parse_error( q(bad character '_'), 1, '<exprs>' ), 2 );
	check_bc( '', [ '-e', "5\n_" ],  "5\n",
		parse_error( q(bad character '_'), 2, '<exprs>' ), 2 );
	check_bc( '', [ '-e', '5', '-e', '_' ], "5\n",
		parse_error( q(bad character '_'), 2, '<exprs>' ), 2 );

	my $lookahead = catfile( $dir, 'error_bad_token_next.bc' );
	check_bc( '', [ $lookahead ], '',
		parse_error( q(bad character '_'), 4, $lookahead ), 2 );

	# interactive mode recovers from errors in standard input only
	my $divide = catfile( $dir, 'error_divide_by_zero.bc' );
	check_bc( "7\n", [ '-i', $divide ], '', math_error('divide by 0'), 1 );
	};

subtest 'statements that wait for more input' => sub {
	check_bc( "if (1) 2\n", [ '-i' ], "2\n" );
	check_bc( "if (0) 2\nelse 3\n", [ '-i' ], "3\n" );
	};

subtest 'files' => sub {
	my $split_1 = catfile( $dir, 'statement_if_split_1.bc' );
	my $split_2 = catfile( $dir, 'statement_if_split_2.bc' );
	check_bc( '', [ $split_1, $split_2 ], '',
		parse_error( 'bad token', 1, $split_2 ), 2 );

	my $quit = catfile( $dir, 'statement_quit.bc' );
	check_bc( "5\n", [ $quit ], "1\n" );

	# halt stops bc even in interactive mode, so stdin is never read
	my $halt = catfile( $dir, 'statement_halt.bc' );
	check_bc( "5\n", [ '-i', $halt ], "8\n" );

	my $no_newline = catfile( $dir, 'statement_no_newline.bc' );
	check_bc( '', [ $no_newline ], "2\n" );
	};

done_testing();
