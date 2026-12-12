use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';

# bin/kill reads the system's signals from %Config at run time, so
# t/kill/files.t can only test the signals of the system it runs on.
# These tests load bin/kill in-process and give it other systems'
# %Config values, to test the FreeBSD rules for them anywhere:
#
#   * Linux, with a realtime range and unnamed numbers below it
#   * Windows, with gaps, no realtime range, and BREAK
#
# Nothing here sends a signal. The cases either list signals, report
# an unknown one, or call str2sig directly.

my $program = 'bin/kill';
my $class   = 'PerlPowerTools::kill';

sanity_test($program);
require_ok( $program );

# The usual sig_name and sig_num for x86_64 Linux: 32 and 33 have no
# names, RTMIN is 34, RTMAX is 64, and IOT, CLD, and POLL are aliases.
my @linux_names = (
	qw(ZERO HUP INT QUIT ILL TRAP ABRT BUS FPE KILL USR1 SEGV USR2 PIPE ALRM
	TERM STKFLT CHLD CONT STOP TSTP TTIN TTOU URG XCPU XFSZ VTALRM PROF
	WINCH IO PWR SYS NUM32 NUM33 RTMIN),
	( map { "NUM$_" } 35 .. 63 ),
	qw(RTMAX IOT CLD POLL),
	);
my @linux_nums = ( 0 .. 64, 6, 17, 29 );

# win32/config.gc in perl's source: 3 has no name, QUIT and BREAK are
# both 21, CHLD and CLD are both 20, and the largest is 25.
my $windows_names = 'ZERO HUP INT QUIT ILL NUM05 NUM06 NUM07 FPE KILL NUM10 SEGV NUM12 PIPE ALRM TERM NUM16 NUM17 NUM18 NUM19 CHLD BREAK ABRT STOP NUM24 CONT CLD';
my $windows_nums  = '0 1 2 21 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 20';

my %table = (
	linux        => $class->signal_table( "@linux_names", "@linux_nums", 'linux' ),
	windows      => $class->signal_table( $windows_names, $windows_nums, 'MSWin32' ),
	windows_sigs => $class->signal_table( $windows_names, $windows_nums, 'linux' ),
	);

my %list = (
	linux => "HUP INT QUIT ILL TRAP ABRT BUS FPE KILL USR1 SEGV USR2 PIPE ALRM TERM STKFLT\n"
	       . "CHLD CONT STOP TSTP TTIN TTOU URG XCPU XFSZ VTALRM PROF WINCH IO PWR SYS\n",
	windows => "HUP INT ILL FPE KILL SEGV PIPE\n"
	         . "ALRM TERM CHLD QUIT ABRT STOP CONT\n",
	);

# Run kill in-process with one of the tables, and return its output,
# error output, and exit status.
sub run_kill {
	my( $system, @args ) = @_;
	my( $out, $err ) = ( '', '' );
	open my $out_fh, '>', \$out or die "Could not open output: $!";
	open my $err_fh, '>', \$err or die "Could not open errors: $!";
	my $status = $class->run(
		{ program => 'kill', signals => $table{$system}, output_fh => $out_fh, error_fh => $err_fh },
		@args,
		);
	close $out_fh;
	close $err_fh;
	return { stdout => $out, stderr => $err, exit => $status };
	}

subtest 'Linux' => sub {
	is_deeply run_kill( linux => '-l' ),
		{ stdout => $list{linux}, stderr => '', exit => 0 },
		'-l lists 1 to 31';

	my %names = (
		32  => '32',        # unnamed, below RTMIN
		33  => '33',
		34  => 'RTMIN',
		35  => 'RTMIN+1',
		49  => 'RTMIN+15',  # (RTMIN + RTMAX) / 2 is the last RTMIN+n
		50  => 'RTMAX-14',
		63  => 'RTMAX-1',
		64  => 'RTMAX',
		137 => 'KILL',      # an exit status
		162 => 'RTMIN',
		);
	foreach my $n ( sort { $a <=> $b } keys %names ) {
		is_deeply run_kill( linux => '-l', $n ),
			{ stdout => "$names{$n}\n", stderr => '', exit => 0 },
			"-l $n is $names{$n}";
		}

	is_deeply run_kill( linux => '-l', 65 ),
		{ stdout => '', stderr => "kill: unknown signal 65; valid signals:\n$list{linux}", exit => 2 },
		'-l 65 is past RTMAX';

	my $kill = $class->new( signals => $table{linux} );
	my %numbers = (
		'RTMIN'      => 34,
		'rtmin'      => 34,
		'SIGRTMIN+1' => 35,
		'RTMIN+30'   => 64,
		'RTMAX-1'    => 63,
		'RTMAX-30'   => 34,
		'RTMAX'      => 64,
		'32'         => 32,
		'64'         => 64,
		'009'        => 9,
		'stkflt'     => 16,
		);
	foreach my $arg ( sort keys %numbers ) {
		is $kill->str2sig($arg), $numbers{$arg}, "$arg is $numbers{$arg}";
		}

	foreach my $arg ( qw(RTMIN+0 RTMAX-0 RTMIN-1 RTMAX+1 RTMIN+31 RTMIN+ RTMINx 65 0 IOT CLD POLL NUM32 BREAK) ) {
		is $kill->str2sig($arg), undef, "$arg is unknown";
		}
	};

subtest 'Windows' => sub {
	is_deeply run_kill( windows => '-l' ),
		{ stdout => $list{windows}, stderr => '', exit => 0 },
		'-l lists the named signals, with gaps';

	my %names = ( 3 => '3', 5 => '5', 20 => 'CHLD', 21 => 'QUIT', 25 => 'CONT', 149 => 'QUIT' );
	foreach my $n ( sort { $a <=> $b } keys %names ) {
		is_deeply run_kill( windows => '-l', $n ),
			{ stdout => "$names{$n}\n", stderr => '', exit => 0 },
			"-l $n is $names{$n}";
		}

	is_deeply run_kill( windows => '-s', 'USR1', '1' ),
		{ stdout => '', stderr => "kill: unknown signal USR1; valid signals:\n$list{windows}", exit => 2 },
		'USR1 is an unknown signal';

	is_deeply run_kill( windows => '-26', '1' ),
		{ stdout => '', stderr => "kill: unknown signal 26; valid signals:\n$list{windows}", exit => 2 },
		'26 is past the largest';

	my $kill = $class->new( signals => $table{windows} );
	my %numbers = ( BREAK => 21, break => 21, SIGBREAK => 21, QUIT => 21, 3 => 3, 25 => 25 );
	foreach my $arg ( sort keys %numbers ) {
		is $kill->str2sig($arg), $numbers{$arg}, "$arg is $numbers{$arg}";
		}
	foreach my $arg ( qw(CLD USR1 26 RTMIN) ) {
		is $kill->str2sig($arg), undef, "$arg is unknown";
		}
	};

subtest 'BREAK is a name only on Windows' => sub {
	my $kill = $class->new( signals => $table{windows_sigs} );
	is $kill->str2sig('BREAK'), undef, 'BREAK is unknown elsewhere';
	is $kill->str2sig('QUIT'), 21, 'QUIT is still 21';
	};

done_testing();
