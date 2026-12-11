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
package Local::tty;
our @ISA = ( 'PerlPowerTools::tty' );

our( $Output, $Error, $Is_tty, $Exit );

sub output_fh { open my $fh, '>>', \$Output or die; $fh }
sub error_fh  { open my $fh, '>>', \$Error  or die; $fh }
sub is_tty    { $Is_tty }
sub exit      { $Exit = $_[1] }
}

sub run_tty {
	my( $is_tty, @args ) = @_;

	local $Local::tty::Output = '';
	local $Local::tty::Error  = '';
	local $Local::tty::Is_tty = $is_tty;
	local $Local::tty::Exit;

	Local::tty->run( @args );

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
	my $name = do { no warnings 'uninitialized'; POSIX::ttyname(0) . "\n" };
	is( $result->{exit},   0,     'exit is 0' );
	is( $result->{stdout}, $name, 'stdout is the tty name' );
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
	is( !! $Class->is_tty, !! -t STDIN, 'is_tty matches -t STDIN' );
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
