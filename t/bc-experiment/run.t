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
	};

done_testing();
