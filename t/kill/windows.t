use strict;
use warnings;

use Test::More;

BEGIN {
	plan skip_all => 'Windows only: these cases use the Win32 emulation of kill'
		unless $^O eq 'MSWin32';
	}

require './t/lib/common.pl';
require './t/kill/kill_signals.pl';

# kill on Windows. Perl's own kill() is the only way to signal a
# process with core modules, and on Windows it's emulated (win32_kill
# in perl's win32/win32.c):
#
#   * signal 0 is true if OpenProcess(PROCESS_TERMINATE) works
#   * INT sends CTRL_C_EVENT and TERM or BREAK send CTRL_BREAK_EVENT
#     to a console process group, with GenerateConsoleCtrlEvent
#   * every other signal is TerminateProcess, with the signal number
#     as the process's exit code
#   * every failure, including a process that doesn't exist, sets $!
#     to EINVAL, never ESRCH
#
# The non-signal behavior (usage, -l, bad signals, bad process IDs) is
# in t/kill/files.t, which runs those cases here too.
#
# UNVERIFIED: none of this has been run on Windows. The expectations
# come from reading win32.c (blead), perlport, and perlfork, and the
# case comments say which part. Fix the expectations, not bin/kill, if
# a real Windows run shows the reading was wrong.

our $TODO;

my $program = 'bin/kill';
my $table   = kill_signal_table();
my @children;

END { local $?; foreach my $pid ( @children ) { kill 'KILL', $pid; waitpid $pid, 0 } }

sanity_test($program);

# A child that sleeps until something ends it. system(1, ...) is the
# Windows way to start a process without waiting, and returns its
# real process ID (perlport, system). UNVERIFIED.
sub start_child {
	my $pid = system( 1, $^X, '-e', 'sleep 1 while 1' );
	die "Could not start a child: $!" unless $pid > 0;
	push @children, $pid;
	return $pid;
	}

# The child's exit code if it ended within SECONDS, or "alive"
sub fate {
	my( $pid, $seconds ) = @_;
	foreach ( 1 .. int( $seconds / 0.05 ) ) {
		if( waitpid( $pid, 1 ) == $pid ) {    # 1 is WNOHANG on Windows
			@children = grep { $_ != $pid } @children;
			return $? >> 8;
			}
		select undef, undef, undef, 0.05;
		}
	return 'alive';
	}

sub kill_case {
	my( $label, %case ) = @_;

	subtest $label => sub {
		my @args = map { kill_expand( $table, $_ ) } @{ $case{args} };
		plan skip_all => 'needs a signal this perl does not have'
			if grep { ! defined } @args;

		my $pid;
		foreach my $arg ( @args ) {
			next unless $arg eq 'PID';
			$arg = $pid = start_child();
			}

		my $r = run_command( $program, \@args, '' );
		$r->{stderr} =~ s/\b$pid\b/PID/g if defined $pid;
		s/\r\n/\n/g for $r->{stdout}, $r->{stderr};

		local $TODO = $case{todo};
		is $r->{stdout}, kill_expand( $table, $case{stdout} ), 'stdout matches';
		is $r->{stderr}, kill_expand( $table, $case{stderr} ), 'stderr matches';
		is $r->{exit},   $case{exit}, 'exit status matches';
		is fate( $pid, $case{fate} eq 'alive' ? 0.5 : 5 ), kill_expand( $table, $case{fate} ),
			"child is $case{fate}" if defined $pid;
		};
	}

# win32.c: signal 9 is TerminateProcess(handle, 9). UNVERIFIED.
kill_case( 'KILL ends the process with exit code 9',
	args => [ '-{NUM:KILL}', 'PID' ], stdout => '', stderr => '', exit => 0,
	fate => '{NUM:KILL}' );

# win32.c: any signal other than 0, INT, TERM, and BREAK is
# TerminateProcess with the signal number as the exit code, so HUP
# ends the process with 1. UNVERIFIED.
kill_case( 'HUP ends the process with exit code 1',
	args => [ '-{NAME:HUP}', 'PID' ], stdout => '', stderr => '', exit => 0,
	fate => '{NUM:HUP}' );

# win32.c: signal 0 only checks that OpenProcess works. UNVERIFIED.
kill_case( 'signal 0 leaves the process alone',
	args => [ '-s', '{NUM:ZERO}', 'PID' ], stdout => '', stderr => '', exit => 0,
	fate => 'alive',
	todo => '-s 0 is an unknown signal instead of signal 0' );

# win32.c: a process that doesn't exist sets EINVAL, not ESRCH.
# UNVERIFIED.
kill_case( 'a missing process is EINVAL',
	args => [ '99999999' ], stdout => '', stderr => "kill: 99999999: {EINVAL}\n", exit => 1,
	todo => 'messages start with the full $0 instead of "kill"' );

# win32.c: a negative ID is a pseudo-process (fork emulation) of the
# calling perl, so another process's is never found, and that is
# EINVAL. UNVERIFIED.
kill_case( 'a negative process ID is EINVAL',
	args => [ '--', '-99999999' ], stdout => '', stderr => "kill: -99999999: {EINVAL}\n", exit => 1,
	todo => '-- is read as the signal name "-" instead of ending the options' );

# %Config on Windows has no USR1 (win32/config.gc), so it's an
# unknown signal like any other name the system lacks. UNVERIFIED.
SKIP: {
	skip 'this perl has a USR1 signal', 1 if exists $table->{number_of}{USR1};
	kill_case( 'a signal Windows lacks is unknown',
		args => [ '-s', 'USR1', 'PID' ], stdout => '',
		stderr => "kill: unknown signal USR1; valid signals:\n{SIGNAL_LIST}\n", exit => 2,
		fate => 'alive',
		todo => 'an unknown signal goes to stdout with the full $0, in a different form, and exits 1 instead of 2' );
	}

done_testing();
