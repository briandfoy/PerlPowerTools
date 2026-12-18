use strict;
use warnings;

use Test::More 1;
use IPC::Run3 qw(run3);

my $Script = 'bin/arch';
my $Class  = 'PerlPowerTools::arch';

subtest setup => sub {
	use lib qw(.);
	require_ok( $Script );
	can_ok( $Class, qw(run error output error_fh output_fh platform handler
		arch uname unix_arch darwin_arch darwin_is_translated mswin32_arch openbsd_arch application_arch solaris_arch
		sunos_arch usage usage_message version_message exit) );
	};

# A subclass that captures output, does not exit, and pretends to be
# whatever platform and machine the test wants
{
package # hide from PAUSE
	Local::arch;
our @ISA = ( 'PerlPowerTools::arch' );

our( $Output, $Error, $Exit, $Platform, @Uname, $Application, $Translated );

sub output_fh { open my $fh, '>>', \$Output or die; $fh }
sub error_fh  { open my $fh, '>>', \$Error  or die; $fh }
sub exit      { $Exit = $_[1] }
sub platform  { $Platform }
sub uname     { @Uname }
sub application_arch { $Application }
sub darwin_is_translated { $Translated }
}

sub run_arch {
	my( $setup, @args ) = @_;

	local $Local::arch::Output   = '';
	local $Local::arch::Error    = '';
	local $Local::arch::Exit;
	local $Local::arch::Platform = $setup->{platform};
	local @Local::arch::Uname    = @{ $setup->{uname} || [] };
	local $Local::arch::Application = $setup->{application};
	local $Local::arch::Translated  = $setup->{translated};

	local $ENV{PROCESSOR_ARCHITECTURE} = $setup->{architecture};
	local $ENV{PROCESSOR_ARCHITEW6432} = $setup->{architew6432};
	delete $ENV{PROCESSOR_ARCHITECTURE} unless defined $setup->{architecture};
	delete $ENV{PROCESSOR_ARCHITEW6432} unless defined $setup->{architew6432};

	Local::arch->run( @args );

	return {
		exit   => $Local::arch::Exit,
		stdout => $Local::arch::Output,
		stderr => $Local::arch::Error,
		};
	}

sub uname_for {
	my( $system, $machine ) = @_;
	[ $system, 'somehost', '1.0', 'v1', $machine ];
	}

subtest constants => sub {
	is( $Class->EX_SUCCESS, 0, 'EX_SUCCESS is 0' );
	is( $Class->EX_FAILURE, 1, 'EX_FAILURE is 1' );
	like( $PerlPowerTools::arch::VERSION, qr/\A[0-9]+\.[0-9]+\z/, 'VERSION looks like a version' );
	};

subtest handler => sub {
	my @table = (
		[ linux    => 'unix_arch'    ],
		[ darwin   => 'darwin_arch'  ],
		[ freebsd  => 'unix_arch'    ],
		[ cygwin   => 'unix_arch'    ],
		[ MSWin32  => 'mswin32_arch' ],
		[ openbsd  => 'openbsd_arch' ],
		[ solaris  => 'solaris_arch' ],
		[ sunos    => 'sunos_arch'   ],
		);

	foreach my $row ( @table ) {
		my( $platform, $handler ) = @$row;
		local $Local::arch::Platform = $platform;
		is( Local::arch->handler, $handler, "$platform uses $handler" );
		}
	};

subtest platforms => sub {
	my @table = (
		[ 'linux',
			{ platform => 'linux', uname => uname_for( Linux => 'x86_64' ) },
			[], "x86_64\n" ],
		[ 'linux, -k does nothing',
			{ platform => 'linux', uname => uname_for( Linux => 'x86_64' ) },
			['-k'], "x86_64\n" ],
		[ 'unknown platform uses uname',
			{ platform => 'plan9', uname => uname_for( Plan9 => 'mips' ) },
			[], "mips\n" ],
		[ 'a sun-like name off of Solaris is left alone',
			{ platform => 'linux', uname => uname_for( Linux => 'sun4m' ) },
			[], "sun4m\n" ],
		[ 'openbsd',
			{ platform => 'openbsd', application => 'amd64',
				uname => uname_for( OpenBSD => 'amd64' ) },
			[], "OpenBSD.amd64\n" ],
		[ 'openbsd, -s',
			{ platform => 'openbsd', application => 'amd64',
				uname => uname_for( OpenBSD => 'amd64' ) },
			['-s'], "amd64\n" ],
		[ 'openbsd macppc',
			{ platform => 'openbsd', application => 'powerpc',
				uname => uname_for( OpenBSD => 'macppc' ) },
			[], "OpenBSD.powerpc\n" ],
		[ 'openbsd macppc, -s',
			{ platform => 'openbsd', application => 'powerpc',
				uname => uname_for( OpenBSD => 'macppc' ) },
			['-s'], "powerpc\n" ],
		[ 'openbsd macppc, -k',
			{ platform => 'openbsd', application => 'powerpc',
				uname => uname_for( OpenBSD => 'macppc' ) },
			['-k'], "OpenBSD.macppc\n" ],
		[ 'openbsd macppc, -ks',
			{ platform => 'openbsd', application => 'powerpc',
				uname => uname_for( OpenBSD => 'macppc' ) },
			['-ks'], "macppc\n" ],
		[ 'openbsd, uname -p fails, falls back to uname -m',
			{ platform => 'openbsd', application => undef,
				uname => uname_for( OpenBSD => 'macppc' ) },
			[], "OpenBSD.macppc\n" ],
		[ 'openbsd, uname -p is empty, falls back to uname -m',
			{ platform => 'openbsd', application => '',
				uname => uname_for( OpenBSD => 'macppc' ) },
			['-s'], "macppc\n" ],
		[ 'linux, -s does nothing',
			{ platform => 'linux', uname => uname_for( Linux => 'x86_64' ) },
			['-s'], "x86_64\n" ],
		[ 'solaris, -s does nothing',
			{ platform => 'solaris', uname => uname_for( SunOS => 'sun4u' ) },
			['-s'], "sun4\n" ],
		[ 'solaris, -s -k',
			{ platform => 'solaris', uname => uname_for( SunOS => 'sun4u' ) },
			['-s', '-k'], "sun4u\n" ],
		[ 'windows, -s does nothing',
			{ platform => 'MSWin32', architecture => 'AMD64' },
			['-s'], "amd64\n" ],
		[ 'solaris',
			{ platform => 'solaris', uname => uname_for( SunOS => 'sun4u' ) },
			[], "sun4\n" ],
		[ 'solaris, -k',
			{ platform => 'solaris', uname => uname_for( SunOS => 'sun4u' ) },
			['-k'], "sun4u\n" ],
		[ 'solaris, i86pc',
			{ platform => 'solaris', uname => uname_for( SunOS => 'i86pc' ) },
			[], "i86pc\n" ],
		[ 'sunos',
			{ platform => 'sunos', uname => uname_for( SunOS => 'sun3x' ) },
			[], "sun3\n" ],
		[ 'sunos, -k',
			{ platform => 'sunos', uname => uname_for( SunOS => 'sun3x' ) },
			['-k'], "sun3x\n" ],
		[ 'macos, apple silicon',
			{ platform => 'darwin', translated => 0, uname => uname_for( Darwin => 'arm64' ) },
			[], "arm64\n" ],
		[ 'macos, apple silicon, -k',
			{ platform => 'darwin', translated => 0, uname => uname_for( Darwin => 'arm64' ) },
			['-k'], "arm64\n" ],
		[ 'macos, rosetta',
			{ platform => 'darwin', translated => 1, uname => uname_for( Darwin => 'x86_64' ) },
			[], "x86_64\n" ],
		[ 'macos, rosetta, -k',
			{ platform => 'darwin', translated => 1, uname => uname_for( Darwin => 'x86_64' ) },
			['-k'], "arm64\n" ],
		[ 'macos, rosetta, -ks',
			{ platform => 'darwin', translated => 1, uname => uname_for( Darwin => 'x86_64' ) },
			['-ks'], "arm64\n" ],
		[ 'macos, intel',
			{ platform => 'darwin', translated => 0, uname => uname_for( Darwin => 'x86_64' ) },
			[], "x86_64\n" ],
		[ 'macos, intel, -k',
			{ platform => 'darwin', translated => 0, uname => uname_for( Darwin => 'x86_64' ) },
			['-k'], "x86_64\n" ],
		[ 'windows, x64',
			{ platform => 'MSWin32', architecture => 'AMD64',
				uname => uname_for( 'Windows NT' => 'wrong' ) },
			[], "amd64\n" ],
		[ 'windows, arm64',
			{ platform => 'MSWin32', architecture => 'ARM64' },
			[], "arm64\n" ],
		[ 'windows, x64, -k',
			{ platform => 'MSWin32', architecture => 'AMD64' },
			['-k'], "amd64\n" ],
		[ 'windows, 32-bit perl on x64',
			{ platform => 'MSWin32', architecture => 'x86', architew6432 => 'AMD64' },
			[], "x86\n" ],
		[ 'windows, 32-bit perl on x64, -k',
			{ platform => 'MSWin32', architecture => 'x86', architew6432 => 'AMD64' },
			['-k'], "amd64\n" ],
		[ 'windows, 32-bit perl on arm64',
			{ platform => 'MSWin32', architecture => 'x86', architew6432 => 'ARM64' },
			[], "x86\n" ],
		[ 'windows, 32-bit perl on arm64, -k',
			{ platform => 'MSWin32', architecture => 'x86', architew6432 => 'ARM64' },
			['-k'], "arm64\n" ],
		[ 'windows, -ks is the same as -k',
			{ platform => 'MSWin32', architecture => 'x86', architew6432 => 'ARM64' },
			['-ks'], "arm64\n" ],
		[ 'windows, -k, empty PROCESSOR_ARCHITEW6432',
			{ platform => 'MSWin32', architecture => 'x86', architew6432 => '' },
			['-k'], "x86\n" ],
		[ 'windows, -k, no environment falls back to uname',
			{ platform => 'MSWin32', uname => uname_for( 'Windows NT' => 'amd64' ) },
			['-k'], "amd64\n" ],
		[ 'windows, 32-bit',
			{ platform => 'MSWin32', architecture => 'x86' },
			[], "x86\n" ],
		[ 'windows, no environment falls back to uname',
			{ platform => 'MSWin32', uname => uname_for( 'Windows NT' => 'amd64' ) },
			[], "amd64\n" ],
		[ 'windows, empty environment falls back to uname',
			{ platform => 'MSWin32', architecture => '', architew6432 => '',
				uname => uname_for( 'Windows NT' => 'x86' ) },
			[], "x86\n" ],
		);

	foreach my $row ( @table ) {
		my( $label, $setup, $args, $stdout ) = @$row;
		subtest $label => sub {
			my $result = run_arch( $setup, @$args );
			is( $result->{exit},   0,       'exit is 0' );
			is( $result->{stdout}, $stdout, 'stdout is as expected' );
			is( $result->{stderr}, '',      'stderr is empty' );
			};
		}
	};

subtest 'option parsing' => sub {
	my $setup = { platform => 'solaris', uname => uname_for( SunOS => 'sun4u' ) };
	my $usage   = "usage: arch [-ks]\n";
	my $version = "arch version $PerlPowerTools::arch::VERSION (PerlPowerTools using Perl $^V)\n";

	my @table = (
		[ '--help',              [ '--help' ],     0, $usage,   '' ],
		[ '--version',           [ '--version' ],  0, $version, '' ],
		[ '-k then --help',      [ '-k', '--help' ], 0, $usage, '' ],
		[ '--help wins over bad argument', [ '--help', 'foo' ], 0, $usage, '' ],
		[ '--version then --help', [ '--version', '--help' ], 0, $version, '' ],
		[ '--help after --',     [ '--', '--help' ], 1, '', $usage ],
		[ '--help after argument', [ 'foo', '--help' ], 1, '', $usage ],
		[ 'illegal before --help', [ '-q', '--help' ], 1, '',
			"arch: illegal option -- q\n$usage" ],
		[ 'repeated -k',         [ '-k', '-k' ],   0, "sun4u\n", '' ],
		[ 'bundled -kk',         [ '-kk' ],        0, "sun4u\n", '' ],
		[ '-- ends options',     [ '--' ],         0, "sun4\n",  '' ],
		[ '-k then --',          [ '-k', '--' ],   0, "sun4u\n", '' ],
		[ 'argument',            [ 'foo' ],        1, '', $usage ],
		[ 'argument after -k',   [ '-k', 'foo' ],  1, '', $usage ],
		[ 'argument after --',   [ '--', 'foo' ],  1, '', $usage ],
		[ 'option after --',     [ '--', '-k' ],   1, '', $usage ],
		[ 'lone dash',           [ '-' ],          1, '', $usage ],
		[ 'illegal option',      [ '-q' ],         1, '',
			"arch: illegal option -- q\n$usage" ],
		[ 'illegal bundled after -s', [ '-sq' ],   1, '',
			"arch: illegal option -- q\n$usage" ],
		[ 'illegal bundled',     [ '-kq' ],        1, '',
			"arch: illegal option -- q\n$usage" ],
		[ 'first illegal named', [ '-k', '-ab' ],  1, '',
			"arch: illegal option -- a\n$usage" ],
		);

	foreach my $row ( @table ) {
		my( $label, $args, $exit, $stdout, $stderr ) = @$row;
		subtest $label => sub {
			my $result = run_arch( $setup, @$args );
			is( $result->{exit},   $exit,   "exit is $exit" );
			is( $result->{stdout}, $stdout, 'stdout is as expected' );
			is( $result->{stderr}, $stderr, 'stderr is as expected' );
			};
		}
	};

subtest 'base class methods' => sub {
	is( $Class->output_fh, \*STDOUT, 'output_fh is STDOUT' );
	is( $Class->error_fh,  \*STDERR, 'error_fh is STDERR' );
	is( $Class->platform,  $^O,      'platform is $^O' );

	require POSIX;
	is_deeply( [ $Class->uname ], [ POSIX::uname() ], 'uname is POSIX::uname' );
	is( $Class->unix_arch, ( POSIX::uname() )[4], 'unix_arch is the machine' );
	is( $Class->arch, $Class->arch({}), 'arch without options' );

	SKIP: {
		skip 'no uname -p on Windows', 1 if $^O eq 'MSWin32';
		my $expected = `uname -p 2>/dev/null`;
		skip 'uname -p does not work here', 1 unless $? == 0;
		chomp $expected;
		is( $Class->application_arch, $expected, 'application_arch is uname -p' );
		}

	SKIP: {
		skip 'sysctl.proc_translated is only on macOS', 1 unless $^O eq 'darwin';
		my $expected = `sysctl -n sysctl.proc_translated 2>/dev/null`;
		$expected = ( $? == 0 and defined $expected and $expected =~ /\A1/ ) ? 1 : 0;
		is( !! $Class->darwin_is_translated, !! $expected,
			'darwin_is_translated matches sysctl' );
		}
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

	run3( [ $^X, @cover, $Script ], \undef, \my $stdout, \my $stderr );
	is( $? >> 8, 0, 'exit is 0' );
	is( $stdout, $Class->arch . "\n", 'stdout is the architecture' );
	is( $stderr, '', 'stderr is empty' );

	run3( [ $^X, @cover, $Script, '-q' ], \undef, \$stdout, \$stderr );
	is( $? >> 8, 1, 'exit is 1 for an illegal option' );
	is( $stdout, '', 'stdout is empty' );
	like( $stderr, qr/arch: illegal option -- q/, 'stderr names the option' );

	run3( [ $^X, @cover, $Script, '--version' ], \undef, \$stdout, \$stderr );
	is( $? >> 8, 0, 'exit is 0 for --version' );
	is( $stdout,
		"arch version $PerlPowerTools::arch::VERSION (PerlPowerTools using Perl $^V)\n",
		'stdout is the version' );
	is( $stderr, '', 'stderr is empty' );

	run3( [ $^X, @cover, $Script, '--help' ], \undef, \$stdout, \$stderr );
	is( $? >> 8, 0, 'exit is 0 for --help' );
	is( $stdout, "usage: arch [-ks]\n", 'stdout is the usage' );
	is( $stderr, '', 'stderr is empty' );
	};

done_testing();
