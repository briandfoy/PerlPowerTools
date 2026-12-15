use strict;
use warnings;

use Config;
use File::Basename qw(basename);
use POSIX qw(WNOHANG);
use Test::More;

require './t/lib/common.pl';
skip_without_test_data();
require './t/kill/kill_signals.pl';

# Each NAME.args file in t/data/kill is one run of kill, with its
# arguments one per line:
#
#   NAME.stdout.txt  expected standard output
#   NAME.stderr.txt  expected standard error
#   NAME.exit        expected exit status
#   NAME.signals     optional, what happened to each child process,
#                    as LABEL=SIGNAL_NAME or LABEL=alive
#   NAME.skip        optional, OSNAME: reason, to skip the case there
#   NAME.derived     optional, says the expected output was worked out
#                    from the FreeBSD source, not captured (see below)
#   NAME.todo        optional, why bin/kill doesn't get this right yet.
#                    Its checks are TODO tests until the file goes away.
#
# The reference is FreeBSD's kill: bin/kill/kill.c at commit
# 3ef02a3d2e853766916a4f80e40ad8ba134b0363 (2025-06-20, "kill: Fix
# support for kill -0") and lib/libc/gen/sig2str.c (str2sig and
# sig2str) at b0334450aa527ccbac7a3c37d1ba75ef96c7be91. There is no
# FreeBSD here, so:
#
#   * Cases without a .derived file were captured from /bin/kill on
#     macOS 15.7.9 (shell_cmds-326, FreeBSD's kill.c with Apple
#     changes), where macOS and FreeBSD agree.
#   * Cases with a .derived file follow the FreeBSD source where macOS
#     does something else, or test signals macOS doesn't have (the
#     realtime range). Those are list_bad_number, list_rtmax_minus,
#     list_rtmin, list_rtmin_plus, list_unnamed, name_sig_number,
#     number_bad, number_too_big, s_number, and s_rtmin_plus. The
#     .derived file says which part of the source it follows.
#
# No signal name or number is hard-coded. They come from this perl's
# %Config, through the placeholders in t/kill/kill_signals.pl:
# {SIGNAL_LIST}, {TOO_BIG}, {NUM:X}, {NAME:X}, {LC:X}, {STATUS:X},
# {ALIAS}, {UNNAMED}, {ESRCH}, and {EINVAL}. A case that needs a
# signal this system doesn't have (RTMIN on macOS, say) skips.
#
# The test only ever signals child processes that it starts itself.
# An argument of PID or PID2 becomes the process ID of a new child
# that sleeps until a signal ends it, and those IDs turn back into
# PID and PID2 in the output. Every other process ID in the cases is
# 99999999 or larger, which no system hands out, or isn't a number.
#
# Line endings are compared as \n, because Windows Perl prints \r\n.
# Windows has no fork and few signals, so cases with child processes
# skip there; t/kill/windows.t has the Windows cases.

our $TODO;

my $program = 'bin/kill';
my $dir     = 't/data/kill';

my $table = kill_signal_table();

my @children;
END { reap( $_, 0 ) foreach @children }

sanity_test($program);

subtest 'signal table agrees with POSIX' => sub {
	my $checked = 0;
	foreach my $name ( qw(HUP INT KILL TERM) ) {
		my $posix = eval { no strict 'refs'; &{"POSIX::SIG$name"}() };
		next unless defined $posix and exists $table->{number_of}{$name};
		is $table->{number_of}{$name}, $posix, "$name is POSIX::SIG$name";
		$checked++;
		}
	pass 'POSIX has none of these signals here' unless $checked;
	};

subtest 'signal list matches macOS' => sub {
	plan skip_all => 'the literal list is from macOS' unless $^O eq 'darwin';
	is kill_signal_list($table), slurp("$dir/signal_list.darwin.txt"),
		'list from %Config is the same as /bin/kill -l';
	};

my @inputs = sort glob( "$dir/*.args" );
ok scalar @inputs, "found cases in $dir";

foreach my $input ( @inputs ) {
	( my $base = $input ) =~ s/\.args\z//;

	subtest basename($base) => sub {
		if( -e "$base.skip" ) {
			my( $os, $reason ) = split /:\s*/, join( ' ', lines("$base.skip") ), 2;
			plan skip_all => $reason if $^O eq $os;
			}

		my @templates = lines($input);
		my $needs_children = grep { /\APID2?\z/ } @templates;
		plan skip_all => 'needs fork and signals'
			if $needs_children and ( $^O eq 'MSWin32' or ! $Config{d_fork} );

		my %expected;
		foreach my $stream ( qw(stdout stderr) ) {
			my $file = "$base.$stream.txt";
			$expected{$stream} = -e $file ? kill_expand( $table, newlines( slurp($file) ) ) : '';
			}
		( $expected{exit} ) = lines("$base.exit");

		my %expected_fate;
		foreach my $line ( lines("$base.signals") ) {
			my( $label, $fate ) = split /=/, $line, 2;
			$expected_fate{$label} = kill_expand( $table, $fate );
			}
		my @args = map { kill_expand( $table, $_ ) } @templates;

		my @missing = grep { ! defined } @args, @expected{ qw(stdout stderr) }, values %expected_fate;
		plan skip_all => 'needs a signal this system does not have' if @missing;

		foreach my $file ( map { "$base.$_" } qw(stdout.txt stderr.txt exit) ) {
			ok -e $file, "$file exists" or return;
			}

		note 'derived from the FreeBSD source: ', join ' ', lines("$base.derived")
			if -e "$base.derived";

		my %pid_of;
		foreach my $arg ( @args ) {
			next unless $arg =~ /\APID2?\z/;
			$pid_of{$arg} = start_child();
			$arg = $pid_of{$arg};
			}

		my $r = run_command( $program, \@args, '' );

		my %fate;
		foreach my $label ( keys %pid_of ) {
			my $wait = $expected_fate{$label} eq 'alive' ? 0.5 : 5;
			$fate{$label} = reap( $pid_of{$label}, $wait );
			}

		foreach my $stream ( qw(stdout stderr) ) {
			$r->{$stream} = newlines( $r->{$stream} );
			foreach my $label ( keys %pid_of ) {
				$r->{$stream} =~ s/\b$pid_of{$label}\b/$label/g;
				}
			}

		local $TODO = -e "$base.todo" ? join( ' ', lines("$base.todo") ) : undef;
		is $r->{stdout}, $expected{stdout}, 'stdout matches';
		is $r->{stderr}, $expected{stderr}, 'stderr matches';
		is $r->{exit},   $expected{exit},   'exit status matches';
		foreach my $label ( sort keys %expected_fate ) {
			is $fate{$label}, $expected_fate{$label}, "$label is $expected_fate{$label}";
			}
		};
	}

done_testing();

# A child process that sleeps until a signal ends it
sub start_child {
	my $pid = fork;
	die "Could not fork: $!" unless defined $pid;
	if( $pid == 0 ) {
		$SIG{$_} = 'DEFAULT' foreach keys %SIG;
		exec { $^X } $^X, '-e', 'sleep 1 while 1' or POSIX::_exit(127);
		}
	push @children, $pid;
	return $pid;
	}

# Wait up to SECONDS for child PID to end, and return the canonical
# name of the signal that ended it. If it's still running, end it,
# reap it, and return "alive".
sub reap {
	my( $pid, $seconds ) = @_;
	@children = grep { $_ != $pid } @children;

	my $tries = int( $seconds / 0.05 ) || 1;
	foreach ( 1 .. $tries ) {
		return kill_signal_name( $table, $? & 127 )
			if waitpid( $pid, WNOHANG ) == $pid;
		select undef, undef, undef, 0.05;
		}

	kill 'KILL', $pid;
	waitpid $pid, 0;
	return 'alive';
	}

# The lines of FILE without their newlines, or nothing if FILE does
# not exist.
sub lines {
	my( $file ) = @_;
	return unless -e $file;
	open my $fh, '<', $file or die "Could not open <$file>: $!";
	chomp( my @lines = <$fh> );
	return @lines;
	}

# TEXT with \r\n line endings turned into \n.
sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r\n/\n/g;
	return $text;
	}

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}
