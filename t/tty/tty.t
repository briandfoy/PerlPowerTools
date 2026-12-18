use strict;
use warnings;

use Test::More 1;
use IPC::Run3 qw(run3);

my $Script = 'bin/tty';
my $Class  = 'PerlPowerTools::tty';

subtest setup => sub {
	use lib qw(.);
	require_ok( $Script );
	can_ok( $Class, qw(run error output error_fh output_fh is_tty usage exit) );
	};

# A subclass that captures output and does not exit
{
package # hide from PAUSE
	Local::tty;
our @ISA = ( 'PerlPowerTools::tty' );

our( $Output, $Error, $Is_tty, $Exit );

sub output_fh { open my $fh, '>>', \$Output or die; $fh }
sub error_fh  { open my $fh, '>>', \$Error  or die; $fh }
sub is_tty    { $Is_tty }
sub ttyname   { '/dev/ttys999' }
sub exit     { $Exit = $_[1] }
}

# A subclass that thinks it is on Windows, but otherwise acts like
# Local::tty
{
package # hide from PAUSE
	Local::tty::Windows;
our @ISA = ( 'PerlPowerTools::tty' );

no warnings 'once';
*output_fh = \&Local::tty::output_fh;
*error_fh  = \&Local::tty::error_fh;
*exit      = \&Local::tty::exit;

sub is_windows { 1 }
}

sub run_tty {
	my( $is_tty, @args ) = @_;
	local $Local::tty::Is_tty = $is_tty;
	run_class( 'Local::tty', @args );
	}

sub run_class {
	my( $class, @args ) = @_;

	local $Local::tty::Output = '';
	local $Local::tty::Error  = '';
	local $Local::tty::Exit;

	$class->run( @args );

	return {
		exit   => $Local::tty::Exit,
		stdout => $Local::tty::Output,
		stderr => $Local::tty::Error,
		};
	}

subtest constants => sub {
	is( $Class->EX_IS_A_TTY,  0, 'EX_IS_A_TTY is 0' );
	is( $Class->EX_NOT_A_TTY, 1, 'EX_NOT_A_TTY is 1' );
	is( $Class->EX_USAGE,     2, 'EX_USAGE is 2' );
	};

subtest 'is a tty' => sub {
	my $result = run_tty( 1 );
	is( $result->{exit},   0,     'exit is 0' );
	is( $result->{stdout}, "/dev/ttys999\n", 'stdout is the tty name' );
	is( $result->{stderr}, '',    'stderr is empty' );
	};

subtest 'is a tty, -s' => sub {
	my $result = run_tty( 1, '-s' );
	is( $result->{exit},   0,  'exit is 0' );
	is( $result->{stdout}, '', 'stdout is empty' );
	is( $result->{stderr}, '', 'stderr is empty' );
	};

subtest 'not a tty' => sub {
	my $result = run_tty( 0 );
	is( $result->{exit}, 1, 'exit is 1' );
	is( $result->{stdout}, "not a tty\n", 'stdout says not a tty' );
	is( $result->{stderr}, '', 'stderr is empty' );
	};

subtest 'not a tty, -s' => sub {
	my $result = run_tty( 0, '-s' );
	is( $result->{exit},   1,  'exit is 1' );
	is( $result->{stdout}, '', 'stdout is empty' );
	is( $result->{stderr}, '', 'stderr is empty' );
	};

subtest 'non-option arguments are ignored' => sub {
	my $result = run_tty( 0, 'foo', '-s', 'bar' );
	is( $result->{exit},   1,  'exit is 1' );
	is( $result->{stdout}, '', 'stdout is empty' );
	is( $result->{stderr}, '', 'stderr is empty' );
	};

subtest 'illegal option' => sub {
	foreach my $is_tty ( 0, 1 ) {
		my $result = run_tty( $is_tty, '-s', '-a', '-b' );
		is( $result->{exit},   2,  "exit is 2 (is_tty $is_tty)" );
		is( $result->{stdout}, '', 'stdout is empty' );
		is( $result->{stderr}, "tty: illegal option -- a\nusage: tty [-s]\n",
			'stderr names the first illegal option and shows usage' );
		}
	};

subtest 'base class methods' => sub {
	is( $Class->output_fh, \*STDOUT, 'output_fh is STDOUT' );
	is( $Class->error_fh,  \*STDERR, 'error_fh is STDERR' );
	is( !! $Class->is_windows, $^O eq 'MSWin32', 'is_windows matches $^O' );

	SKIP: {
		skip 'is_tty and ttyname do not use POSIX on Windows', 2 if $^O eq 'MSWin32';
		is( !! $Class->is_tty, !! -t STDIN, 'is_tty matches -t STDIN' );
		require POSIX;
		is( $Class->ttyname, POSIX::ttyname(0), 'ttyname matches POSIX::ttyname' );
		}
	};

# Stand-ins for the Win32 modules. A subtest makes one loadable by
# putting it in %INC.
{
package # hide from PAUSE
	Win32::Console;
our $Mode;
sub STD_INPUT_HANDLE { -10 }
sub new  { bless {}, $_[0] }
sub Mode { $Mode }

package # hide from PAUSE
	Win32API::File;
our( $Handle, $Type );
sub GetOsFHandle   { $Handle }
sub GetFileType    { $Type }
sub FILE_TYPE_CHAR { 2 }

package # hide from PAUSE
	Win32::API;
our( $New_fails, $Pipe );
sub new  { $New_fails ? undef : bless {}, $_[0] }
sub Call {
	return 0 unless defined $Pipe;
	my $name = Encode::encode( 'UTF-16LE', $Pipe );
	substr( $_[3], 0, 4 + length $name ) = pack( 'L', length $name ) . $name;
	1;
	}
}

sub run_windows {
	my( $setup, @args ) = @_;
	require Encode;

	local %INC = %INC;
	foreach my $module ( @{ $setup->{modules} } ) {
		( my $file = "$module.pm" ) =~ s{::}{/}g;
		$INC{$file} = __FILE__;
		}

	local $Win32::Console::Mode    = $setup->{mode};
	local $Win32API::File::Handle  = exists $setup->{handle} ? $setup->{handle} : 42;
	local $Win32API::File::Type    = $setup->{type};
	local $Win32::API::New_fails   = $setup->{new_fails};
	local $Win32::API::Pipe        = $setup->{pipe};

	run_class( 'Local::tty::Windows', @args );
	}

subtest windows => sub {
	plan skip_all => 'uses stand-ins for the real Win32 modules'
		if $^O eq 'MSWin32';

	my $msys   = '\\msys-1888ae32e00d56aa-pty0-from-master';
	my $cygwin = '\\cygwin-c5e39b7a9d22bafb-pty3-from-master';
	my @pipe_modules = qw(Win32API::File Win32::API);

	my @table = (
		[ 'Win32::Console, console',
			{ modules => ['Win32::Console'], mode => 7 },
			0, "CON\n" ],
		[ 'Win32::Console, not a console, no Win32::API',
			{ modules => ['Win32::Console'], mode => '' },
			1, "not a tty\n" ],
		[ 'Win32API::File, character device',
			{ modules => ['Win32API::File'], type => 2 },
			0, "CON\n" ],
		[ 'Win32API::File, pipe, no Win32::API',
			{ modules => ['Win32API::File'], type => 3 },
			1, "not a tty\n" ],
		[ 'MSYS2 pty',
			{ modules => \@pipe_modules, type => 3, pipe => $msys },
			0, "/dev/pty0\n" ],
		[ 'Cygwin pty',
			{ modules => \@pipe_modules, type => 3, pipe => $cygwin },
			0, "/dev/pty3\n" ],
		[ 'some other pipe',
			{ modules => \@pipe_modules, type => 3, pipe => '\\some-pipe' },
			1, "not a tty\n" ],
		[ 'no pipe name',
			{ modules => \@pipe_modules, type => 3, pipe => undef },
			1, "not a tty\n" ],
		[ 'Win32::API cannot find the function',
			{ modules => \@pipe_modules, type => 3, pipe => $msys, new_fails => 1 },
			1, "not a tty\n" ],
		[ 'no OS handle',
			{ modules => \@pipe_modules, type => 3, pipe => $msys, handle => 0 },
			1, "not a tty\n" ],
		);

	foreach my $row ( @table ) {
		my( $label, $setup, $exit, $stdout ) = @$row;
		subtest $label => sub {
			my $result = run_windows( $setup );
			is( $result->{exit},   $exit,   "exit is $exit" );
			is( $result->{stdout}, $stdout, 'stdout is as expected' );
			is( $result->{stderr}, '',      'stderr is empty' );

			$result = run_windows( $setup, '-s' );
			is( $result->{exit},   $exit, "exit is $exit with -s" );
			is( $result->{stdout}, '',    'stdout is empty with -s' );
			};
		}

	subtest 'no Win32 modules' => sub {
		local %INC = %INC;
		is( !! Local::tty::Windows->win32_is_console, !! -t STDIN,
			'win32_is_console falls back to -t STDIN' );
		is( Local::tty::Windows->win32_pipe_name, undef,
			'win32_pipe_name is undef' );
		};
	};

subtest 'base class exit' => sub {
	my $pid = fork;
	plan skip_all => "Could not fork: $!" unless defined $pid;
	if( $pid == 0 ) { $Class->exit(37) }
	waitpid $pid, 0;
	is( $? >> 8, 37, 'child exited with 37' );
	};

subtest 'run as a program' => sub {
	my @cover = exists $INC{'Devel/Cover.pm'} ? '-MDevel::Cover' : ();
	run3( [ $^X, @cover, $Script, '-q' ], \undef, \my $stdout, \my $stderr );
	is( $? >> 8, 2, 'exit is 2 for an illegal option' );
	is( $stdout, '', 'stdout is empty' );
	like( $stderr, qr/tty: illegal option -- q/, 'stderr names the option' );
	};

done_testing();
