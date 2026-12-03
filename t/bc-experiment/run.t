use strict;
use warnings;

use File::Spec::Functions qw(catfile);
use Test::More;

require './t/lib/common.pl';
require './t/bc-experiment/lib/harness.pl';

delete $ENV{BC_DEBUG};

my $program = 'bin/bc-experiment';
my $class   = 'PerlPowerTools::bc';

my $dir    = catfile( qw(t data bc-experiment) );
my $empty_1 = catfile( $dir, 'empty_1.bc' );
my $empty_2 = catfile( $dir, 'empty_2.bc' );
my $junk    = catfile( $dir, 'junk.bc' );
my $missing = catfile( $dir, 'missing.bc' );

sanity_test($program);

subtest 'input files' => sub {
	ok -d $dir, "$dir exists";
	foreach my $file ( $empty_1, $empty_2 ) {
		ok( ( -e $file and -z $file ), "$file exists and is empty" );
		}
	ok -s $junk, "$junk exists and is not empty";
	ok ! -e $missing, "$missing does not exist (good)";
	};

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	can_ok( $class, qw(run input_fh output_fh error_fh output error debug is_interactive) );
	};

subtest 'empty input' => sub {
	my $r = run_bc( '' );
	is $r->{rc},     0,  'returns 0';
	is $r->{output}, '', 'no output';
	is $r->{error},  '', 'no error';

	$r = run_bc( "\n   \n\t\n" );
	is $r->{rc},     0,  'whitespace-only input returns 0';
	is $r->{error},  '', 'no error for whitespace-only input';
	};

subtest 'bad options' => sub {
	foreach my $tuple ( [ '-Z', 'Z' ], [ '--bogus', 'bogus' ] ) {
		my( $arg, $name ) = @$tuple;
		my $r = run_bc( '', $arg );
		is $r->{rc},     4,  "$arg returns 4";
		is $r->{output}, '', "$arg has no output";
		is $r->{error},  qq(\nFatal error: bad command-line option: "$name"\n\n),
			"$arg error message";
		}
	};

subtest 'missing option arguments' => sub {
	my @tuples = (
		[ '-e',           q('e' ("expression")) ],
		[ '--expression', q('e' ("expression")) ],
		[ '-f',           q('f' ("file"))       ],
		[ '-I',           q('I' ("ibase"))      ],
		);
	foreach my $tuple ( @tuples ) {
		my( $arg, $name ) = @$tuple;
		my $r = run_bc( '', $arg );
		is $r->{rc},    4, "$arg returns 4";
		is $r->{error}, qq(\nFatal error: option requires an argument: $name\n\n),
			"$arg error message";
		}
	};

# -I, -O, and -S set ibase, obase, and scale before any input runs.
# The argument is a bc number read in base 10, cut to an integer. The
# expected results come from /usr/bin/bc (Gavin D. Howard's bc 6.7.6).
# To check this table against a real bc, set BC_REFERENCE to it.
subtest '-I, -O, and -S' => sub {
	my $bad_argument = sub { qq(\nFatal error: bad option argument: "$_[0]"\n\n) };
	my $bad_range    = sub { "\nRuntime error: bad $_[0]: must be $_[1]\n\n" };
	my $overflow     = "\nMath error: overflow: number cannot fit\n\n";
	my $max          = '18446744073709551615';

	my @cases = (
		[ [ qw(-I 16) ],             "ibase\nFF\n",  "16\n255\n" ],
		[ [ '--ibase=2' ],           "ibase\n11\n",  "2\n3\n" ],
		[ [ qw(-O 16) ],             "obase\n255\n", "10\nFF\n" ],
		[ [ '--obase=2' ],           "obase\n5\n",   "10\n101\n" ],
		[ [ qw(-S 5) ],              "scale\n1/3\n", "5\n.33333\n" ],
		[ [ '--scale=3' ],           "scale\n",      "3\n" ],
		[ [ qw(-I 16 -I 8) ],        "ibase\n",      "8\n" ],
		[ [ qw(-I 1 -I 16) ],        "ibase\n",      "16\n" ],
		[ [ qw(-I 10.5) ],           "ibase\n",      "10\n" ],
		[ [ qw(-I 16.) ],            "ibase\n",      "16\n" ],
		[ [ qw(-I 016) ],            "ibase\n",      "16\n" ],
		[ [ qw(-I 1A) ],             "ibase\n",      "20\n" ],
		[ [ qw(-I Z) ],              "ibase\n",      "35\n" ],
		[ [ qw(-S 1.5) ],            "scale\n",      "1\n" ],
		[ [ qw(-O 99999) ],          "obase\n",      " 00001 00000\n" ],
		[ [ qw(-l -S 3) ],           "scale\n",      "3\n" ],
		[ [ qw(-S 0 -l) ],           "scale\n",      "0\n" ],
		[ [ qw(-I 16 -s) ],          "ibase\n",      "16\n" ],
		[ [ qw(-I 16 -l) ],          "e(1)\n",       "2.71828182845904523536\n" ],
		[ [ qw(-S 2) ],              "define f() { return scale }; f()\n", "2\n" ],
		[ [ '-S', '18446744073709551614' ], "scale\n", "18446744073709551614\n" ],

		# bc's own "not given" value
		[ [ '-I', $max ],            "ibase\n",      "10\n" ],
		[ [ '-O', $max ],            "obase\n",      "10\n" ],
		[ [ '-S', $max ],            "scale\n",      "0\n" ],
		[ [ '-S', $max, '-l' ],      "scale\n",      "20\n" ],

		[ [ qw(-I abc) ],            "1\n", '', $bad_argument->('abc'),    4 ],
		[ [ qw(-I -3) ],             "1\n", '', $bad_argument->('-3'),     4 ],
		[ [ qw(-I +5) ],             "1\n", '', $bad_argument->('+5'),     4 ],
		[ [ '-I', ' 16' ],           "1\n", '', $bad_argument->(' 16'),    4 ],
		[ [ qw(-I 0x10) ],           "1\n", '', $bad_argument->('0x10'),   4 ],
		[ [ qw(-I 1e1) ],            "1\n", '', $bad_argument->('1e1'),    4 ],
		[ [ qw(-I 10.5.5) ],         "1\n", '', $bad_argument->('10.5.5'), 4 ],
		[ [ qw(-S -1) ],             "1\n", '', $bad_argument->('-1'),     4 ],
		[ [ qw(-O 1_0) ],            "1\n", '', $bad_argument->('1_0'),    4 ],
		[ [ qw(-I -e ibase) ],       "1\n", '', $bad_argument->('-e'),     4 ],

		[ [ qw(-I 1) ],              "1\n", '', $bad_range->( ibase => '[2, 36]' ), 3 ],
		[ [ qw(-I 37) ],             "1\n", '', $bad_range->( ibase => '[2, 36]' ), 3 ],
		[ [ '-I', '' ],              "1\n", '', $bad_range->( ibase => '[2, 36]' ), 3 ],
		[ [ qw(-I .5) ],             "1\n", '', $bad_range->( ibase => '[2, 36]' ), 3 ],
		[ [ qw(-I FF) ],             "1\n", '', $bad_range->( ibase => '[2, 36]' ), 3 ],
		[ [ qw(-i -I 1) ],           "1\n", '', $bad_range->( ibase => '[2, 36]' ), 3 ],
		[ [ qw(-O 1000000001) ],     "1\n", '', $bad_range->( obase => '[0, 1000000000]' ), 3 ],
		[ [ qw(-I 1 -O 1000000001) ], "1\n", '', $bad_range->( obase => '[0, 1000000000]' ), 3 ],

		# -c clamps the digits of the options after it, but not before
		[ [ qw(-c -I 1A) ],          "ibase\n",      "19\n" ],
		[ [ qw(-C -I 1A) ],          "ibase\n",      "20\n" ],
		[ [ qw(-I 1A -c) ],          "ibase\n",      "20\n" ],
		[ [ qw(-c -I Z) ],           "ibase\n",      "35\n" ],
		[ [ qw(-c -I G) ],           "ibase\n",      "16\n" ],
		[ [ qw(-c -S 1A) ],          "scale\n",      "19\n" ],
		[ [ qw(-c -O 1A) ],          "obase\n",      " 01 00\n" ],

		[ [ '-S', '18446744073709551616' ], "1\n", '', $overflow, 1 ],
		[ [ '-I', '99999999999999999999999' ], "1\n", '', $overflow, 1 ],

		# The first bad argument wins, and range errors come after all
		# of the arguments.
		[ [ qw(-I abc -Z) ],         "1\n", '', $bad_argument->('abc'), 4 ],
		[ [ qw(-Z -I abc) ],         "1\n", '', qq(\nFatal error: bad command-line option: "Z"\n\n), 4 ],
		[ [ qw(-I 1 -Z) ],           "1\n", '', qq(\nFatal error: bad command-line option: "Z"\n\n), 4 ],
		[ [ '-S', '99999999999999999999999', '-I', 'abc' ], "1\n", '', $overflow, 1 ],
		[ [ '-I', 'abc', '-S', '99999999999999999999999' ], "1\n", '', $bad_argument->('abc'), 4 ],
		[ [ '-I', '1', '-S', '99999999999999999999999' ],   "1\n", '', $overflow, 1 ],
		);
	foreach my $case ( @cases ) {
		my( $args, $input, $output, $error, $rc ) = @$case;
		check_bc( $input, $args, $output, $error, $rc );
		}
	};

# -r can redefine any keyword that POSIX bc doesn't have, including
# some that the man page doesn't list, but no other word.
subtest '-r' => sub {
	my @allowed = qw(
		abs asciify continue divmod else global_stacks halt irand
		is_number is_string last leading_zero limits line_length maxibase
		maxobase maxrand maxscale modexp print rand read seed stream
		);
	foreach my $keyword ( @allowed ) {
		check_bc( "1\n", [ '-r', $keyword ], "1\n" );
		}
	check_bc( "abs = 3; abs\n", [ '--redefine=abs' ], "3\n" );
	check_bc( "abs = 1; halt = 2; abs + halt\n", [ qw(-r abs -r halt) ], "3\n" );

	my $bad = sub { qq(\nFatal error: bad option argument: "$_[0]"\n\n) };
	foreach my $word ( qw(sqrt length scale ibase obase define auto if while for break quit return xyz A), '' ) {
		check_bc( "1\n", [ '-r', $word ], '', $bad->($word), 4 );
		}

	# the first bad option wins
	check_bc( "1\n", [ qw(-r xyz -Z) ], '', $bad->('xyz'), 4 );
	check_bc( "1\n", [ qw(-Z -r xyz) ], '', qq(\nFatal error: bad command-line option: "Z"\n\n), 4 );
	check_bc( "1\n", [ qw(-r xyz -I abc) ], '', $bad->('xyz'), 4 );
	check_bc( "1\n", [ qw(-I abc -r xyz) ], '', $bad->('abc'), 4 );
	};

# BC_DIGIT_CLAMP and BC_EXPR_EXIT are on if their values start with a
# nonzero integer, as C's strtoul(value, NULL, 0) reads it, with hex
# and octal, and off otherwise. Without them, clamping is off and bc
# exits after -e and -f.
my @on  = ( '1', '2', '-1', ' 1', "\t1", '1 ', '1x', '1e5', '+1', '007',
	'0x1', '0X10', '-0x1', '99999999999999999999' );
my @off = ( '0', '', 'abc', '  -0', '08', '09', '0x0', '0x', '0xg', '0b1', '0 1', '- 1' );

subtest 'BC_DIGIT_CLAMP' => sub {
	foreach my $value ( @on, @off ) {
		local $ENV{BC_DIGIT_CLAMP} = $value;
		my $on = grep { $_ eq $value } @on;
		check_bc( "ibase=3; AB\n", [], $on ? "8\n" : "41\n" );
		}

	local $ENV{BC_DIGIT_CLAMP} = 1;
	check_bc( "ibase=3; AB\n", [ '-C' ], "41\n" );
	check_bc( "ibase\n", [ qw(-I 1A) ], "19\n" );
	check_bc( "ibase\n", [ qw(-C -I 1A) ], "20\n" );

	$ENV{BC_DIGIT_CLAMP} = 0;
	check_bc( "ibase=3; AB\n", [ '-c' ], "8\n" );
	};

subtest 'BC_EXPR_EXIT' => sub {
	my $file = catfile( $dir, 'env args space.bc' );
	foreach my $value ( @on, @off ) {
		local $ENV{BC_EXPR_EXIT} = $value;
		my $on = grep { $_ eq $value } @on;
		check_bc( "5\n", [ qw(-e 1) ],          $on ? "1\n" : "1\n5\n" );
		check_bc( "5\n", [ '-f', $empty_1 ],    $on ? '' : "5\n" );
		check_bc( "5\n", [ '-e', 1, $file ],    $on ? "1\n" : "1\n7\n5\n" );
		check_bc( "5\n", [],                    "5\n" );
		}

	local $ENV{BC_EXPR_EXIT} = 0;
	check_bc( "5\n", [ qw(-e quit) ], '' );

	$ENV{BC_EXPR_EXIT} = 1;
	check_bc( "5\n", [ qw(-e 1 -f -) ], "1\n5\n" );
	};

# BC_ENV_ARGS has arguments that come before the command line's. They
# are split on whitespace, but a word that starts with a quote goes to
# the same quote, with no escapes. Their -e and -f don't make bc exit
# afterward, and their -S, -I, and -O count only if the command line
# doesn't give those.
subtest 'BC_ENV_ARGS' => sub {
	my $define = catfile( $dir, 'env_args_define.bc' );
	my $space  = "$dir/env args space.bc";
	my $bad = sub { qq(\nFatal error: bad command-line option: "$_[0]"\n\n) };
	my $cannot_open = sub { "\nFatal error: cannot open file: $_[0]\n    0: (main)\n\n" };

	my @cases = (
		# BC_ENV_ARGS         args                   input        output, error, exit
		[ $define,            [],                    "f()\n",     "42\n" ],
		[ qq("$space"),       [],                    "x\n",       "7\n7\n" ],
		[ qq('$space'),       [],                    "x\n",       "7\n7\n" ],
		[ '-l',               [],                    "scale\n",   "20\n" ],
		[ '  -l  ',           [],                    "scale\n",   "20\n" ],
		[ '-q -l',            [],                    "scale\n",   "20\n" ],
		[ '-e 5',             [],                    "6\n",       "5\n6\n" ],
		[ '-e 5 -f -',        [],                    "6\n",       "5\n6\n" ],
		[ q(-e 'x=3; x'),     [],                    "x\n",       "3\n3\n" ],
		[ q(-e "x=4; x"),     [],                    "x\n",       "4\n4\n" ],
		[ '-e "1;2" -e 3',    [],                    "4\n",       "1\n2\n3\n4\n" ],
		[ '"-e" 9',           [],                    "6\n",       "9\n6\n" ],
		[ '-e"9"',            [],                    "6\n",       "96\n" ],
		[ q(''),              [],                    "6\n",       "6\n" ],
		[ '""',               [],                    "6\n",       "6\n" ],
		[ '',                 [],                    "6\n",       "6\n" ],
		[ '-e 1',             [ '-e', 2 ],           "6\n",       "1\n2\n" ],
		[ '-e 1',             [ $define ],           "f()\n",     "1\n42\n" ],
		# all the expressions run before any file, even BC_ENV_ARGS's
		[ $define,            [ '-e', 'f()' ],       "6\n",       '', "\nRuntime error: undefined function: f()\n    0: (main)\n\n", 3 ],
		[ '-S 5',             [],                    "scale\n",   "5\n" ],
		[ '-S 5',             [ qw(-S 3) ],          "scale\n",   "3\n" ],
		[ '-S 5',             [ '-l' ],              "scale\n",   "5\n" ],
		[ '-S 5',             [ qw(-S 18446744073709551615) ], "scale\n", "5\n" ],
		[ '-l',               [ qw(-S 3) ],          "scale\n",   "3\n" ],
		[ '-I 18446744073709551615', [],             "ibase\n",   "10\n" ],
		[ '-e 1 -f -',        [],                    "6\n",       "1\n6\n" ],
		[ '-f -',             [],                    "6\n",       "6\n" ],
		[ '-f -',             [ qw(-e 1) ],          "6\n",       '', $bad->('-e (--expression)'), 4 ],
		[ '-f - -e 1',        [],                    "6\n",       '', $bad->('-e (--expression)'), 4 ],
		[ '-Z',               [],                    "6\n",       '', $bad->('Z'), 4 ],
		[ '-Z',               [ '-Y' ],              "6\n",       '', $bad->('Z'), 4 ],
		[ '-I 1',             [],                    "6\n",       '', "\nRuntime error: bad ibase: must be [2, 36]\n\n", 3 ],
		[ 'nofile.bc',        [],                    "6\n",       '', $cannot_open->('nofile.bc'), 4 ],
		[ '"ab"cd',           [],                    "6\n",       '', $cannot_open->('ab'), 4 ],
		[ '-e "5"6',          [],                    "6\n",       "5\n", $cannot_open->('6'), 4 ],
		[ "$define -l",       [],                    "6\n",       '', $cannot_open->('-l'), 4 ],
		[ '-e "unclosed',     [],                    "6\n",       '', $bad->('"unclosed'), 4 ],
		[ q(-e 'x),           [],                    "6\n",       '', $bad->(q('x)), 4 ],
		[ '  "ab',            [],                    "6\n",       '', $bad->('  "ab'), 4 ],
		[ '-e 1 "',           [],                    "6\n",       '', $bad->('"'), 4 ],
		[ '-e "unclosed',     [ '-Z' ],              "6\n",       '', $bad->('"unclosed'), 4 ],
		);
	foreach my $case ( @cases ) {
		my( $env, $args, $input, $output, $error, $rc ) = @$case;
		local $ENV{BC_ENV_ARGS} = $env;
		check_bc( $input, $args, $output, $error, $rc );
		}
	};

subtest 'help' => sub {
	foreach my $arg ( qw(-h --help) ) {
		my $r = run_bc( '', $arg );
		is $r->{rc},    0,  "$arg returns 0";
		like $r->{output}, qr/^usage: bc /m, "$arg shows usage";
		is $r->{error}, '', "$arg has no error";
		}
	};

subtest 'version' => sub {
	foreach my $arg ( qw(-v -V --version) ) {
		my $r = run_bc( '', $arg );
		is $r->{rc}, 0, "$arg returns 0";
		like $r->{output}, qr/\Abc \S+ \(PerlPowerTools\)\n/, "$arg shows version";
		is $r->{error}, '', "$arg has no error";
		}
	};

subtest 'accepts the options from man bc' => sub {
	my @arg_lists = (
		map( { [ $_ ] } qw(-c -C -g -i -L -l -P -q -R -s -w -z) ),
		[ qw(-E 1) ], [ qw(-I 10) ], [ qw(-O 10) ], [ qw(-S 0) ], [ qw(-r abs) ],
		[ qw(-ql) ],
		map( { [ $_ ] } qw(
			--digit-clamp --no-digit-clamp --global-stacks --interactive
			--no-line-length --mathlib --no-prompt --quiet --no-read-prompt
			--standard --warn --leading-zeroes
			--seed=1 --ibase=10 --obase=10 --scale=0 --redefine=abs
			) ),
		);
	foreach my $args ( @arg_lists ) {
		my $r = run_bc( '', @$args );
		is $r->{rc},    0,  "@$args returns 0";
		is $r->{error}, '', "@$args has no error";
		}
	};

subtest 'file errors' => sub {
	my $r = run_bc( '', $missing );
	is $r->{rc},    4, 'missing file returns 4';
	is $r->{error}, "\nFatal error: cannot open file: $missing\n    0: (main)\n\n",
		'missing file error message';

	$r = run_bc( '', $dir );
	is $r->{rc},    4, 'directory returns 4';
	is $r->{error}, "\nFatal error: path is a directory: $dir\n    0: (main)\n\n",
		'directory error message';

	$r = run_bc( '', '-' );
	is $r->{rc},    4, 'a lone - is a file name, not stdin';
	is $r->{error}, "\nFatal error: cannot open file: -\n    0: (main)\n\n",
		'lone - error message';
	};

subtest 'options stop at the first file' => sub {
	my $r = run_bc( '', $empty_1, '-e', '1' );
	is $r->{rc},    4, 'returns 4';
	is $r->{error}, "\nFatal error: cannot open file: -e\n    0: (main)\n\n",
		'-e after a file is a file name';
	};

subtest 'nothing may follow -f -' => sub {
	my @tuples = (
		[ [ '-f', '-', '-e', '1'      ], '-e (--expression)' ],
		[ [ '-f', '-', '-f', $empty_1 ], '-f (--file)'       ],
		);
	foreach my $tuple ( @tuples ) {
		my( $args, $name ) = @$tuple;
		my $r = run_bc( '', @$args );
		is $r->{rc},    4, "@$args returns 4";
		is $r->{error}, qq(\nFatal error: bad command-line option: "$name"\n\n),
			"@$args error message";
		}
	};

# Like /usr/bin/bc: with -e or -f, bc runs those and exits, ignoring
# any file arguments, unless -f - says to keep going. Then the file
# arguments run, and stdin comes last.
subtest 'input order' => sub {
	local $ENV{BC_DEBUG} = 1;
	my @tuples = (
		[ [],                                          [ '<stdin>' ] ],
		[ [ $empty_1, $empty_2 ],                      [ $empty_1, $empty_2, '<stdin>' ] ],
		[ [ '-e', '' ],                                [ '<exprs>' ] ],
		[ [ '-e', '', '-f', '-' ],                     [ '<exprs>', '<stdin>' ] ],
		[ [ '-f', $empty_1, '-e', '', $empty_2 ],      [ $empty_1, '<exprs>' ] ],
		[ [ '-e', '', $missing ],                      [ '<exprs>' ] ],
		[ [ '-f', '-', $empty_1 ],                     [ $empty_1, '<stdin>' ] ],
		[ [ '-e', '', '-f', '-', $empty_1, $empty_2 ], [ '<exprs>', $empty_1, $empty_2, '<stdin>' ] ],
		);
	foreach my $tuple ( @tuples ) {
		my( $args, $expected ) = @$tuple;
		my $r = run_bc( '', @$args );
		is $r->{rc}, 0, "(@$args) returns 0";
		my @read = $r->{error} =~ m/^debug: reading (.+)$/mg;
		is_deeply \@read, $expected, "(@$args) reads in the right order"
			or diag( $r->{error} );
		}
	};

# Until the parser exists (step 4), any non-blank input is a parse
# error. This subtest changes then.
subtest 'errors and interactive mode' => sub {
	local $ENV{BC_DEBUG} = 1;

	my $r = run_bc( '', $junk, $empty_1 );
	is $r->{rc}, 2, 'a parse error returns 2';
	like $r->{error}, qr/^Parse error: /m, 'saw parse error';
	my @read = $r->{error} =~ m/^debug: reading (.+)$/mg;
	is_deeply \@read, [ $junk ], 'stops at the error when not interactive';

	# Like /usr/bin/bc, interactive mode recovers only from errors in
	# standard input. An error in a file still stops bc.
	$r = run_bc( '', '-i', $junk, $empty_1 );
	is $r->{rc}, 2, 'a parse error in a file returns 2 even when interactive';
	@read = $r->{error} =~ m/^debug: reading (.+)$/mg;
	is_deeply \@read, [ $junk ], 'stops at an error in a file even when interactive';

	$r = run_bc( "1 2\n5\n", '-i' );
	is $r->{rc}, 0, 'interactive mode returns 0 after a parse error in stdin';
	is $r->{output}, "5\n", 'keeps going after an error in stdin when interactive';
	};

subtest 'debug output' => sub {
	my $r = run_bc( '' );
	unlike $r->{error}, qr/debug:/, 'no debug output without BC_DEBUG';

	local $ENV{BC_DEBUG} = 1;
	$r = run_bc( '' );
	like $r->{error}, qr/^debug: /m, 'debug output with BC_DEBUG';
	is $r->{rc}, 0, 'debug output does not change the exit status';
	};

subtest 'as a separate process' => sub {
	my $r = run_command( $program, [], '' );
	is $r->{exit},   0,  'empty input exits 0';
	is $r->{stdout}, '', 'no output';

	$r = run_command( $program, [ '-Z' ], '' );
	is $r->{exit}, 4, 'bad option exits 4';
	like $r->{stderr}, qr/bad command-line option/, 'saw error message';

	# Like bc, output that comes before an error shows up before it
	# when standard output and standard error go to the same place.
	require IPC::Run3;
	my( $input, $merged ) = ( "5\n1/0\n", '' );
	IPC::Run3::run3( [ $^X, $program ], \$input, \$merged, \$merged );
	$merged =~ s/\r\n/\n/g;
	is $merged, "5\n\nMath error: divide by 0\n    0: (main)\n\n",
		'output before an error comes first';
	};

done_testing();
