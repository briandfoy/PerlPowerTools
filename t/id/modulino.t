use strict;
use warnings;

use Test::More;

require './t/lib/common.pl';

# Load bin/id as a module and give it its own users, groups, and
# process credentials through new(), for what the system tests can't
# set up: a setuid process, IDs with no names, no groups, no login
# name, and no passwd entry for the real uid.
#
# The expected output follows FreeBSD's id.c (freebsd-src
# 92a533ed1d3c81a772815f90cc9aff9237a4429c): id_print, group, pretty,
# pline, dir, shell, and the err(3) calls for getlogin and getpwuid.

my $program = 'bin/id';
my $class   = 'PerlPowerTools::id';

# send id's output to the strings that run_id sets up
{
package PerlPowerTools::id::Test;
our @ISA = qw(PerlPowerTools::id);

sub output_fh { $_[0]{out_fh} }
sub error_fh  { $_[0]{err_fh} }
}

sanity_test($program);

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	can_ok( $class, qw(run new output error output_fh error_fh) );
	};

my @users = (
	{ name => 'root',   passwd => '*', uid => 0,          gid => 0,          class => '',
	  change => 0, expire => 0, gecos => 'Charlie Root', dir => '/root',      shell => '/bin/sh' },
	{ name => 'alice',  passwd => '*', uid => 1001,       gid => 100,        class => 'staff',
	  change => 5, expire => 6, gecos => 'Alice',        dir => '/home/alice', shell => '/bin/tcsh' },
	{ name => 'nobody', passwd => '*', uid => 4294967294, gid => 4294967294, class => '',
	  change => 0, expire => 0, gecos => 'Unprivileged', dir => '/nonexistent', shell => '/usr/sbin/nologin' },
	);

my @groups = (
	{ name => 'wheel',    gid => 0,   members => [ 'root' ] },
	{ name => 'operator', gid => 5,   members => [ 'root', 'alice' ] },
	{ name => 'staff',    gid => 100, members => [ 'alice' ] },
	{ name => 'video',    gid => 44,  members => [ 'alice', 'alice' ] },
	{ name => 'wheel2',   gid => 5,   members => [ 'alice' ] },
	);

# alice, running a program that is setuid root and setgid wheel
my %setuid = (
	real_uid       => 1001,
	effective_uid  => 0,
	real_gid       => 100,
	effective_gid  => 0,
	process_groups => [ 100, 100, 5, 44 ],
	login          => 'alice',
	);

# a process whose IDs have no names, no groups, and no login name
my %nameless = (
	real_uid       => 4242,
	effective_uid  => 4242,
	real_gid       => 4343,
	effective_gid  => 4343,
	process_groups => [],
	login          => undef,
	);

subtest 'euid and egid differ' => sub {
	output_is( \%setuid, [],
		"uid=1001(alice) gid=100(staff) euid=0(root) egid=0(wheel) groups=100(staff),5(operator),44(video)\n" );
	output_is( \%setuid, [ '-u' ],  "0\n" );
	output_is( \%setuid, [ '-ur' ], "1001\n" );
	output_is( \%setuid, [ '-un' ], "root\n" );
	output_is( \%setuid, [ '-g' ],  "0\n" );
	output_is( \%setuid, [ '-gr' ], "100\n" );
	output_is( \%setuid, [ '-gnr' ], "staff\n" );
	output_is( \%setuid, [ '-G' ],  "100 5 44\n" );
	output_is( \%setuid, [ '-p' ],
		"uid\talice\neuid\troot\nrgid\tstaff\ngroups\tstaff operator video\n" );
	output_is( \%setuid, [ '-d' ],  "/home/alice\n" );
	output_is( \%setuid, [ '-s' ],  "/bin/tcsh\n" );
	output_is( \%setuid, [ '-P' ],  "alice:*:1001:100:staff:5:6:Alice:/home/alice:/bin/tcsh\n" );
	};

subtest 'login name differs' => sub {
	output_is( { %setuid, login => 'root' }, [ '-p' ],
		"login\troot\nuid\talice\neuid\troot\nrgid\tstaff\ngroups\tstaff operator video\n" );
	};

subtest 'IDs with no names' => sub {
	output_is( \%nameless, [],      "uid=4242 gid=4343\n" );
	output_is( \%nameless, [ '-un' ], "4242\n" );
	output_is( \%nameless, [ '-gn' ], "4343\n" );
	output_is( \%nameless, [ '-G' ],  "\n" );
	output_is( { %nameless, process_groups => [ 4343, 5, 4444 ] }, [ '-Gn' ],
		"4343 operator 4444\n" );
	output_is( { %nameless, process_groups => [ 4343, 5 ] }, [],
		"uid=4242 gid=4343 groups=4343,5(operator)\n" );
	output_is( { %nameless, effective_uid => 0, effective_gid => 4545 }, [],
		"uid=4242 gid=4343 euid=0(root) egid=4545\n" );
	output_is( { %nameless, login => 'alice', effective_uid => 0 }, [ '-p' ],
		"login\talice\nuid\t4242\neuid\troot\ngroups\t\n" );
	};

subtest 'no login name' => sub {
	error_like( \%nameless, [ '-p' ], qr/\Aid: getlogin: .+\n\z/ );
	};

subtest 'no passwd entry for the real uid' => sub {
	foreach my $option ( qw(-P -d -s) ) {
		error_like( \%nameless, [ $option ], qr/\Aid: getpwuid: .+\n\z/ );
		}
	};

subtest 'a user' => sub {
	# the primary group first, then the groups that list alice, once
	output_is( \%nameless, [ 'alice' ],
		"uid=1001(alice) gid=100(staff) groups=100(staff),5(operator),44(video)\n" );
	output_is( \%nameless, [ '1001' ],
		"uid=1001(alice) gid=100(staff) groups=100(staff),5(operator),44(video)\n" );
	output_is( \%nameless, [ '-G', 'alice' ],  "100 5 44\n" );
	output_is( \%nameless, [ '-Gn', 'alice' ], "staff operator video\n" );
	output_is( \%nameless, [ '-p', 'alice' ],  "uid\talice\ngroups\tstaff operator video\n" );
	output_is( \%nameless, [ '-unr', 'alice' ], "alice\n" );
	output_is( \%nameless, [ '-gn', 'alice' ], "staff\n" );
	error_like( \%nameless, [ 'bob' ], qr/\Aid: bob: no such user\n\z/ );
	};

subtest '-P uses %d' => sub {
	output_is( \%nameless, [ '-P', 'nobody' ],
		"nobody:*:-2:-2::0:0:Unprivileged:/nonexistent:/usr/sbin/nologin\n" );
	};

# Perl can't make these calls, so id fails as FreeBSD does when the
# first call fails, with the label from auditid(), maclabel(), or
# main(), and the text for ENOSYS
subtest 'unsupported options' => sub {
	require POSIX;
	my $enosys = do { local $! = POSIX::ENOSYS(); "$!" };

	my %label = ( '-A' => 'getaudit', '-M' => 'mac_prepare_type', '-c' => 'loginclass' );
	foreach my $option ( sort keys %label ) {
		error_like( \%setuid, [ $option ], qr/\Aid: \Q$label{$option}: $enosys\E\n\z/ );
		}

	# -c isn't in the "only one of" group, and comes first
	error_like( \%setuid, [ '-cu' ], qr/\Aid: loginclass: \Q$enosys\E\n\z/ );
	};

# On Windows, id answers from the login name and the environment,
# and fails as if the call it needs wasn't implemented for the rest.
# This is PerlPowerTools' own choice, since FreeBSD has no Windows.
subtest 'Windows' => sub {
	require POSIX;
	my $enosys = do { local $! = POSIX::ENOSYS(); "$!" };

	my %windows = ( os => 'MSWin32', login => 'alice' );

	local $ENV{USERPROFILE} = 'C:\\Users\\alice';
	local $ENV{COMSPEC}     = 'C:\\Windows\\system32\\cmd.exe';

	output_is( \%windows, [],               "uid=(alice)\n" );
	output_is( \%windows, [ '-a' ],         "uid=(alice)\n" );
	output_is( \%windows, [ '-un' ],        "alice\n" );
	output_is( \%windows, [ '-unr' ],       "alice\n" );
	output_is( \%windows, [ '-p' ],         "uid\talice\n" );
	output_is( \%windows, [ '-pn' ],        "uid\talice\n" );
	output_is( \%windows, [ '-d' ],         "C:\\Users\\alice\n" );
	output_is( \%windows, [ '-s' ],         "C:\\Windows\\system32\\cmd.exe\n" );

	my %fails = (
		getuid    => [ [ '-u' ], [ '-ur' ] ],
		getgid    => [ [ '-g' ], [ '-gn' ], [ '-gr' ] ],
		getgroups => [ [ '-G' ], [ '-Gn' ] ],
		getpwuid  => [ [ '-P' ] ],
		getpwnam  => [ [ 'alice' ], [ '-un', 'alice' ], [ '-d', 'alice' ], [ '0' ] ],
		getaudit  => [ [ '-A' ] ],
		mac_prepare_type => [ [ '-M' ] ],
		loginclass       => [ [ '-c' ] ],
		);

	foreach my $label ( sort keys %fails ) {
		foreach my $args ( @{ $fails{$label} } ) {
			error_like( \%windows, $args, qr/\Aid: \Q$label: $enosys\E\n\z/ );
			}
		}

	# usage errors come first, as everywhere else
	error_like( \%windows, [ '-n' ],  qr/\Ausage: id \[user\]\n/ );
	error_like( \%windows, [ '-x' ],  qr/\Aid: illegal option -- x\nusage: id/ );
	error_like( \%windows, [ 'alice', 'bob' ], qr/\Aid: extra argument: 'bob'\nusage: id/ );

	# no login name
	foreach my $args ( [], [ '-un' ], [ '-p' ] ) {
		error_like( { %windows, login => undef }, $args, qr/\Aid: getlogin: \Q$enosys\E\n\z/ );
		}

	# no environment variable for -d or -s. The local above puts them
	# back after this subtest.
	delete $ENV{USERPROFILE};
	delete $ENV{COMSPEC};
	error_like( \%windows, [ '-d' ], qr/\Aid: getpwuid: \Q$enosys\E\n\z/ );
	error_like( \%windows, [ '-s' ], qr/\Aid: getpwuid: \Q$enosys\E\n\z/ );
	};

done_testing();

# Run id with SETUP's system values and ARGS, and check that it
# succeeds with EXPECTED on stdout and nothing on stderr.
sub output_is {
	my( $setup, $args, $expected ) = @_;

	subtest "id @$args" => sub {
		my $r = run_id( $setup, @$args );
		is $r->{output}, $expected, 'stdout matches';
		is $r->{error},  '',        'nothing on stderr';
		is $r->{rc},     0,         'returns 0';
		};
	}

# Run id with SETUP's system values and ARGS, and check that it fails
# with nothing on stdout and an error that matches PATTERN.
sub error_like {
	my( $setup, $args, $pattern ) = @_;

	subtest "id @$args fails" => sub {
		my $r = run_id( $setup, @$args );
		is   $r->{output}, '',       'nothing on stdout';
		like $r->{error},  $pattern, 'error message';
		is   $r->{rc},     1,        'returns 1';
		};
	}

sub run_id {
	my( $setup, @args ) = @_;
	my( $output, $error ) = ( '', '' );

	open my $out_fh, '>', \$output or die "Could not open output: $!";
	open my $err_fh, '>', \$error  or die "Could not open error: $!";

	my $rc = PerlPowerTools::id::Test->run(
		{
		program   => 'id',
		os        => 'freebsd', # the fake users need Unix, even on Windows
		users     => \@users,
		groups    => \@groups,
		%$setup,
		out_fh    => $out_fh,
		err_fh    => $err_fh,
		},
		@args
		);

	close $_ for ( $out_fh, $err_fh );

	return { rc => $rc, output => $output, error => $error };
	}
