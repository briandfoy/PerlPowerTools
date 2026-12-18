use strict;
use warnings;

use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

# These cases load bin/xargs as a module, for what the command line
# can't set up: a terminal for -p and -o, a failing sysconf, and the
# pieces that only matter on Windows. The subclasses read and write
# strings instead of the real standard handles.

my $program = 'bin/xargs';
sanity_test($program);

ok require( "./$program" ), "$program loads as a module";
my $class = 'PerlPowerTools::xargs';

my $dir = tempdir( CLEANUP => 1 );

{
package # hide from PAUSE
	Local::Xargs;
our @ISA = ( 'PerlPowerTools::xargs' );

sub input_fh  { $_[0]{test_in}  }
sub output_fh { $_[0]{test_out} }
sub error_fh  { $_[0]{test_err} }

sub tty_path  { exists $_[0]{test_tty}  ? $_[0]{test_tty}  : $_[0]->SUPER::tty_path  }
sub null_path { exists $_[0]{test_null} ? $_[0]{test_null} : $_[0]->SUPER::null_path }
}

{
package # hide from PAUSE
	Local::Recorder;
our @ISA = ( 'Local::Xargs' );

# Remember each command instead of running it
sub run_command {
	my( $self, @argv ) = @_;
	push @{ $self->{commands} }, [ @argv ];
	return 1;
	}
}

{
package # hide from PAUSE
	Local::Dies;
our @ISA = ( 'Local::Xargs' );
sub _run { die "boom\n" }
}

{
package # hide from PAUSE
	Local::DiesObject;
our @ISA = ( 'Local::Xargs' );
sub _run { die bless {}, 'Local::NotExit' }
}

{
package # hide from PAUSE
	Local::NoStatus;
our @ISA = ( 'Local::Xargs' );
sub _run { return }
}

# Run CLASS with INPUT as standard input and ARGS as the command line,
# along with any extra OPTIONS for new(). Returns a hash of the exit
# status, the output, the error output, and the recorded commands.
sub run_xargs {
	my( $run_class, $input, $args, %options ) = @_;

	open my $in, '<', \$input or die "Could not open input: $!";
	my( $out, $err ) = ( '', '' );
	open my $out_fh, '>', \$out or die "Could not open output: $!";
	open my $err_fh, '>', \$err or die "Could not open error: $!";

	my @commands;
	my $status = $run_class->run(
		{
		test_in  => $in,
		test_out => $out_fh,
		test_err => $err_fh,
		commands => \@commands,
		%options,
		},
		@$args
		);
	close $out_fh;
	close $err_fh;

	return {
		status   => $status,
		stdout   => $out,
		stderr   => $err,
		commands => \@commands,
		};
	}

# A new object that writes its errors into the returned string ref
sub new_xargs {
	my( %options ) = @_;
	my $err = '';
	open my $err_fh, '>', \$err or die "Could not open error: $!";
	my $self = Local::Xargs->new( test_err => $err_fh, arg_max => 100_000, %options );
	return( $self, \$err );
	}

# The exit status that CODE dies with, or undef if it doesn't
sub exit_status {
	my( $code ) = @_;
	return if eval { $code->(); 1 };
	my $error = $@;
	return $error->status if ref $error and eval { $error->isa('PerlPowerTools::xargs::Exit') };
	die $error;
	}

sub spew {
	my( $file, $data ) = @_;
	open my $fh, '>:raw', $file or die "Could not open >$file: $!";
	print {$fh} $data;
	close $fh;
	return $file;
	}

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}

subtest 'options hash' => sub {
	my $r = run_xargs( 'Local::Recorder', "a b\n", [ 'cmd' ] );
	is $r->{status}, 0, 'exit status is 0';
	is_deeply $r->{commands}, [ [ qw(cmd a b) ] ], 'ran the command once';
	is $r->{stderr}, '', 'no error output';
	};

subtest 'internal errors' => sub {
	my $r = run_xargs( 'Local::Dies', '', [] );
	is $r->{status}, 1, 'a die exits 1';
	is $r->{stderr}, "xargs: internal error: boom\n", 'the message';

	$r = run_xargs( 'Local::DiesObject', '', [] );
	is $r->{status}, 1, 'an object that is not an exit exits 1';
	like $r->{stderr}, qr/\Axargs: internal error: Local::NotExit=HASH/, 'the message';

	$r = run_xargs( 'Local::NoStatus', '', [] );
	is $r->{status}, 1, 'no status and no error exits 1';
	is $r->{stderr}, "xargs: internal error: unknown error\n", 'the message';
	};

subtest 'option callbacks' => sub {
	my( $x ) = new_xargs();
	my @utility = $x->process_arguments( qw(-P 0 -o -p cmd -n 1) );
	is_deeply \@utility, [ qw(cmd -n 1) ], 'the utility keeps its options';
	is $x->{maxprocs}, $class->INT_MAX, '-P 0 has no limit';
	ok $x->{oflag}, '-o sets oflag';
	ok $x->{pflag}, '-p sets pflag';

	foreach my $letter ( qw(R S) ) {
		my( $y, $err ) = new_xargs();
		is exit_status( sub { $y->process_arguments( "-$letter", 'x', 'cmd' ) } ), 1,
			"-$letter x exits 1";
		is $$err, "xargs: -$letter x: invalid\n", "-$letter x message";
		}
	};

subtest 'getopt messages' => sub {
	my( $x ) = new_xargs();
	my @table = (
		[ "Unknown option: q\n",                  undef,      'invalid option -- q' ],
		[ "Option max-args requires an argument\n", '--max-args', "option `--max-args' requires an argument" ],
		[ "Option max is ambiguous (max-args, max-procs)\n", '--max', "option `--max' is ambiguous" ],
		[ "Option max is ambiguous (max-args, max-procs)\n", '-q',    "option `--max' is ambiguous" ],
		[ "Option null does not take an argument\n", '--null=1', "option `--null' doesn't allow an argument" ],
		[ "Option null does not take an argument\n", '-q',       "option `--null' doesn't allow an argument" ],
		[ "Something else\n",                     '-q',       'Something else' ],
		);

	foreach my $row ( @table ) {
		my( $warning, $current, $expected ) = @$row;
		is $x->_getopt_message( $warning, $current ), $expected, $expected;
		}

	local $ENV{POSIXLY_CORRECT} = 1;
	is $x->_getopt_message( "Unknown option: q\n", '-q' ), 'illegal option -- q',
		'POSIXLY_CORRECT says illegal';
	};

subtest 'parse_number' => sub {
	my( $x ) = new_xargs();
	my @table = (
		[ undef,        'invalid'   ],
		[ '-' . 9 x 19, 'too small' ],
		[ 9 x 19,       'too large' ],
		[ 11,           'too large' ],
		[ 0,            'too small' ],
		);
	foreach my $row ( @table ) {
		my( $value, $error ) = @$row;
		my $label = defined $value ? $value : 'undef';
		is_deeply [ $x->parse_number( $value, 1, 10 ) ], [ undef, $error ], "$label is $error";
		}
	is_deeply [ $x->parse_number( ' +05', 1, 10 ) ], [ 5, undef ], '+05 is 5';
	};

subtest 'arg_max' => sub {
	require POSIX;
	foreach my $value ( undef, 0 ) {
		my( $x, $err ) = new_xargs();
		no warnings 'redefine';
		local *POSIX::sysconf = sub { $value };
		my $label = defined $value ? $value : 'undef';
		if( $^O eq 'MSWin32' ) {
			is $x->arg_max, 32767, "sysconf returning $label is 32767 on Windows";
			next;
			}
		is exit_status( sub { $x->arg_max } ), 1, "sysconf returning $label exits 1";
		is $$err, "xargs: sysconf(_SC_ARG_MAX) failed\n", 'the message';
		}
	};

subtest 'default_size' => sub {
	my( $x ) = new_xargs();
	require Config;

	local %ENV = ( A => 'b' );
	my $pointer = $Config::Config{ptrsize} || 4;
	is $x->default_size(10_000), 10_000 - 4096 - ( 4 + $pointer ), 'one variable';

	no warnings 'once';
	local *Config::Config = { ptrsize => 0 };
	is $x->default_size(10_000), 10_000 - 4096 - ( 4 + 4 ), 'a pointer is 4 without ptrsize';
	};

subtest 'parsing' => sub {
	my @table = (
		[ 'a NUL without -0',        "a\0b\n",            [],               [ "a\0b" ] ],
		[ 'quotes and blanks in -0', "a\"b'c d\\e\0f\0", [ '-0' ],         [ "a\"b'c d\\e", 'f' ] ],
		[ 'backslash in quotes',     "'a\\b' \"c\\d\"\n", [],              [ 'a\\b', 'c\\d' ] ],
		);
	foreach my $row ( @table ) {
		my( $label, $input, $args, $expected ) = @$row;
		my $r = run_xargs( 'Local::Recorder', $input, $args );
		is_deeply $r->{commands}, [ [ $class->ECHO, @$expected ] ], $label;
		}

	# The first argument is empty, so -I uses only the second
	my $r = run_xargs( 'Local::Recorder', "'' b\n", [ qw(-I {} cmd [{}]) ] );
	is_deeply $r->{commands}, [ [ qw(cmd [b]) ] ], '-I after an empty argument';
	};

subtest '_getchar at the end' => sub {
	my( $x ) = new_xargs();
	open my $in, '<', \ '' or die "Could not open input: $!";
	@{$x}{qw(in ibuf ipos)} = ( $in, '', 0 );
	is $x->_getchar, undef, 'nothing to read';
	ok $x->{ieof}, 'at the end';
	is $x->_getchar, undef, 'still nothing after the end';
	};

subtest 'strnsubst' => sub {
	is_deeply [ $class->can('strnsubst')->( 'abc', 'b', 'X', 0 ) ], [ 'abc', 0 ],
		'a size of 0 copies the string';
	is_deeply [ $class->can('strnsubst')->( 'abc', 'b', 'X', 3 ) ], [ 'ab', 0 ],
		'a string exactly the size loses its last byte';
	};

# A utility that writes its arguments, and its standard input if it
# has any, into the file named by its first argument
my @writer = ( $^X, '-e',
	'open my $f, q(>>), shift or die; print $f qq(@ARGV\n); print $f <STDIN> if @ARGV && $ARGV[0] eq q(stdin)' );

subtest '-p' => sub {
	my $out = catfile( $dir, 'p.txt' );

	my @table = (
		[ 'no terminal', undef,           1, "@writer $out a\n"   ],
		[ 'yes',         "y\n",           1, "@writer $out a?..." ],
		[ 'no',          "n\n",           0, "@writer $out a?..." ],
		[ 'no answer',   '',              0, "@writer $out a?..." ],
		);

	foreach my $row ( @table ) {
		my( $label, $answer, $ran, $stderr ) = @$row;
		unlink $out;
		my $tty = defined $answer
			? spew( catfile( $dir, 'tty' ), $answer )
			: catfile( $dir, 'no-such-tty' );
		my $r = run_xargs( 'Local::Xargs', "a\n", [ '-p', @writer, $out ], test_tty => $tty );
		is $r->{status}, 0, "$label: exit status is 0";
		is $r->{stderr}, $stderr, "$label: prompt";
		is( ( -e $out ? 1 : 0 ), $ran, "$label: " . ( $ran ? 'ran' : 'did not run' ) );
		}

	require I18N::Langinfo;
	my $tty = spew( catfile( $dir, 'tty' ), "y\n" );
	foreach my $pattern ( '', '(' ) {
		unlink $out;
		no warnings qw(once redefine);
		local *I18N::Langinfo::langinfo = sub { $pattern };
		my $r = run_xargs( 'Local::Xargs', "a\n", [ '-p', @writer, $out ], test_tty => $tty );
		my $ran = $pattern eq '' ? 1 : 0;
		is( ( -e $out ? 1 : 0 ), $ran, "yes pattern <$pattern>: " . ( $ran ? 'ran' : 'did not run' ) );
		}
	};

subtest '-o' => sub {
	plan skip_all => 'Windows has no fork' if $^O eq 'MSWin32';
	my $out = catfile( $dir, 'o.txt' );
	my $tty = spew( catfile( $dir, 'tty' ), "from the terminal\n" );
	my $r = run_xargs( 'Local::Xargs', "stdin\n", [ '-o', @writer, $out ], test_tty => $tty );
	is $r->{status}, 0, 'exit status is 0';
	is slurp($out), "stdin\nfrom the terminal\n", 'the utility read the terminal';
	};

subtest 'child standard input' => sub {
	plan skip_all => 'Windows has no fork' if $^O eq 'MSWin32';
	my $out = catfile( $dir, 'null.txt' );

	# The utility keeps the test's standard input, which may be a
	# terminal, so it doesn't read it
	my $r = run_xargs( 'Local::Xargs', "a\n", [ @writer, $out ],
		test_null => catfile( $dir, 'no-such-null' ) );
	is $r->{status}, 0, 'without the null device, the utility still runs';
	is slurp($out), "a\n", 'with its argument';

	# Standard input is closed, so the null device opens as fd 0
	unlink $out;
	open my $saved, '<&', \*STDIN or die "Could not dup STDIN: $!";
	close STDIN;
	$r = run_xargs( 'Local::Xargs', "stdin\n", [ @writer, $out ] );
	open STDIN, '<&', $saved or die "Could not restore STDIN: $!";
	is $r->{status}, 0, 'with standard input closed, the utility runs';
	is slurp($out), "stdin\n", 'with no input';
	};

subtest 'wait_children' => sub {
	plan skip_all => 'Windows has no fork' if $^O eq 'MSWin32';
	require Errno;
	require POSIX;

	# A child that isn't one of xargs's
	my $stray = fork;
	die "Could not fork: $!" unless defined $stray;
	POSIX::_exit(0) if $stray == 0;
	sleep 1;
	my $out = catfile( $dir, 'stray.txt' );
	my $r = run_xargs( 'Local::Xargs', "a\n", [ @writer, $out ] );
	is $r->{status}, 0, 'another child does not matter';
	is slurp($out), "a\n", 'the utility ran';
	waitpid $stray, 0;

	# Only the first child that couldn't exec is reported
	my( $x, $err ) = new_xargs( maxprocs => 1, childerr => Errno::ENOENT() );
	foreach ( 1 .. 2 ) {
		my $pid = fork;
		die "Could not fork: $!" unless defined $pid;
		POSIX::_exit(0) if $pid == 0;
		$x->{pids}{$pid} = 1;
		}
	is exit_status( sub { $x->wait_children( 'nope', 1 ) } ), 127, 'exits 127';
	is scalar( () = $$err =~ m/nope:/g ), 1, 'one message';
	is_deeply $x->{pids}, {}, 'reaped both children';
	};

subtest '_xexit' => sub {
	my( $x, $err ) = new_xargs();
	is exit_status( sub { $x->_xexit } ), 1, 'exits 1';
	is $$err, '', 'no message';
	};

# Nothing starts, so this runs everywhere, Windows too
subtest 'Windows spawn, missing command' => sub {
	require Errno;
	my $enoent = do { local $! = Errno::ENOENT(); "$!" };

	my( $x, $err ) = new_xargs();
	is exit_status( sub { $x->_spawn_windows('no-such-xargs-utility') } ), 127,
		'a command that is not there exits 127';
	is $$err, "xargs: no-such-xargs-utility: $enoent\n", 'the message';
	};

subtest 'Windows spawn' => sub {
	# On Windows this would start the command for real. Elsewhere,
	# system(1, ...) tries to run a program named 1, which fails like
	# a command that Windows can't find.
	plan skip_all => 'only for systems other than Windows' if $^O eq 'MSWin32';
	local $SIG{__WARN__} = sub { warn @_ unless $_[0] =~ m/\ACan't exec "1"/ };

	# perl is there, so these get as far as system
	my( $x, $err ) = new_xargs();
	is exit_status( sub { $x->_spawn_windows($^X) } ), 127, 'a command that does not start exits 127';
	like $$err, qr/\Axargs: \Q$^X\E: /, 'the message';

	( $x, $err ) = new_xargs( oflag => 1, test_tty => spew( catfile( $dir, 'tty' ), '' ) );
	is exit_status( sub { $x->_spawn_windows($^X) } ), 127, 'with -o, a command that does not start exits 127';

	( $x, $err ) = new_xargs( oflag => 1, test_tty => catfile( $dir, 'no-such-tty' ) );
	is exit_status( sub { $x->_spawn_windows($^X) } ), 1, 'with -o and no terminal, exits 1';
	like $$err, qr/\Axargs: can't open /, 'the message';
	};

subtest '_win32_find' => sub {
	my $find = $class->can('_win32_find');

	ok $find->($^X), 'a path to a file';
	ok ! $find->( catfile( $dir, 'no-such-xargs-utility' ) ), 'a path to nothing';
	ok ! $find->($dir), 'a path to a directory';

	my $bin = catfile( $dir, 'bin' );
	mkdir $bin or die "Could not mkdir $bin: $!";
	spew( catfile( $bin, 'tool.EXE' ), '' );
	spew( catfile( $bin, 'plain' ),    '' );

	local $ENV{PATH}    = $bin;
	local $ENV{PATHEXT} = '.COM;;.EXE';
	ok $find->('tool'),      'a name in PATH with a PATHEXT extension';
	ok $find->('tool.EXE'),  'a name in PATH with its extension';
	ok $find->('plain'),     'a name in PATH as it is';
	ok ! $find->('missing'), 'a name in nothing';

	delete local $ENV{PATHEXT};
	ok $find->('tool'), 'the default PATHEXT has .EXE';
	};

subtest '_win32_quote' => sub {
	my $quote = $class->can('_win32_quote');
	my @table = (
		[ 'a b',     '"a b"'        ],
		[ 'a"b',     '"a\\"b"'      ],
		[ 'a\\"b',   '"a\\\\\\"b"'  ],
		[ 'a\\',     '"a\\\\"'      ],
		[ 'a\\b',    '"a\\b"'       ],
		);
	foreach my $row ( @table ) {
		my( $arg, $expected ) = @$row;
		is $quote->($arg), $expected, "<$arg> is <$expected>";
		}
	};

subtest 'echo' => sub {
	my @table = (
		[ [ qw(-n a b) ], 'a b'   ],
		[ [ 'a' ],        "a\n"   ],
		[ [],             "\n"    ],
		);
	foreach my $row ( @table ) {
		my( $args, $expected ) = @$row;
		my $buffer = '';
		{
		local *STDOUT;
		open STDOUT, '>', \$buffer or die "Could not open STDOUT: $!";
		$class->new->echo(@$args);
		close STDOUT;
		}
		is $buffer, $expected, "echo <@$args>";
		}
	};

subtest 'default paths' => sub {
	is $class->tty_path, ( $^O eq 'MSWin32' ? 'CON' : '/dev/tty' ), 'tty_path';
	};

done_testing();
