use strict;
use warnings;

use Config;
use Test::More;

require './t/lib/common.pl';

# id with no user argument reports on the process that runs it.
#
# The reference is FreeBSD's id, read from source, since there is no
# FreeBSD id to run here:
#
#	usr.bin/id/id.c  freebsd-src 92a533ed1d3c81a772815f90cc9aff9237a4429c
#	                 (2025-11-02, "id: Fix WITHOUT_AUDIT build")
#	usr.bin/id/id.1  freebsd-src e09104dfb76a36b65a64bd315bd1520941c4beed
#
# The formats come from id_print, group, pretty, pline, dir, and shell.
# Where macOS agrees, it was also checked against macOS /usr/bin/id
# (shell_cmds, id.c 8.2 (Berkeley) 2/16/94) on Darwin 24.6.0, which
# printed these for one user:
#
#	id      uid=501(brian) gid=20(staff) groups=20(staff),101(access_bpf),...
#	id -G   20 101 12 61 79 80 ...
#	id -Gn  staff access_bpf everyone localaccounts ...
#	id -p   login<TAB>root
#	        uid<TAB>brian
#	        groups<TAB>staff access_bpf everyone ...
#	id -P   brian:********:501:20::0:0:brian d foy:/Users/brian:/usr/local/bin/bash
#
# From the FreeBSD source only:
#
#	* The group list for the process is getgroups(2), in its order,
#	  skipping a group that is the same as the one before it. macOS
#	  uses getgrouplist_2 instead, so its list can be longer.
#	* -d and -s print the real uid's home directory and shell, which
#	  macOS does not have.
#
# -A, -M, and -c report audit, MAC, and login class information that
# Perl cannot get, so there are no output tests for them.
#
# The values depend on who runs the tests, so the expected output comes
# from Perl's own $<, $>, $(, $), getpwuid, and getgrgid. The getgroups
# list is $( after its first number.

our $TODO;

my $program = 'bin/id';

# Windows Perl dies with "unimplemented" for these. t/id/usage.t still
# runs there.
plan skip_all => "this platform has no user and group database ($^O)"
	unless eval { my @pw = getpwuid($<); my @gr = getgrgid( 0 + $( ); 1 };

sanity_test($program);

my $ruid = $<;
my $euid = $>;
my( $rgid, @getgroups ) = split ' ', $(;
my( $egid ) = split ' ', $);
my @groups = adjacent_unique(@getgroups);

my $user_name = user_name($ruid);

my $hash_todo = 'bin/id puts the groups in a hash, so their order is random';

subtest 'default format' => sub {
	my $expected = "uid=$ruid" . paren( user_name($ruid) )
		. " gid=$rgid" . paren( group_name($rgid) );
	$expected .= " euid=$euid" . paren( user_name($euid) ) if $euid != $ruid;
	$expected .= " egid=$egid" . paren( group_name($egid) ) if $egid != $rgid;
	$expected .= ' groups=' . join ',', map { $_ . paren( group_name($_) ) } @groups
		if @groups;
	$expected .= "\n";

	my $todo = $hash_todo;
	$todo .= '; bin/id puts euid before gid' if $euid != $ruid;

	foreach my $args ( [], [ '-a' ], [ '--' ] ) {
		output_is( $args, $expected, $todo );
		}
	};

subtest '-u' => sub {
	output_is( [ '-u' ],             "$euid\n" );
	output_is( [ '-u', '-r' ],       "$ruid\n" );
	output_is( [ '-ur' ],            "$ruid\n" );
	output_is( [ '-un' ],            name_or_number( user_name($euid), $euid ) . "\n" );
	output_is( [ '-u', '-n' ],       name_or_number( user_name($euid), $euid ) . "\n" );
	output_is( [ '-unr' ],           name_or_number( user_name($ruid), $ruid ) . "\n" );
	output_is( [ '-un', '-r' ],      name_or_number( user_name($ruid), $ruid ) . "\n" );
	output_is( [ '-a', '-u' ],       "$euid\n" );
	};

subtest '-g' => sub {
	output_is( [ '-g' ],             "$egid\n" );
	output_is( [ '-gr' ],            "$rgid\n" );
	output_is( [ '-gn' ],            name_or_number( group_name($egid), $egid ) . "\n" );
	output_is( [ '-g', '-n' ],       name_or_number( group_name($egid), $egid ) . "\n" );
	output_is( [ '-gnr' ],           name_or_number( group_name($rgid), $rgid ) . "\n" );
	};

subtest '-G' => sub {
	my $numbers = join( ' ', @groups ) . "\n";
	my $names   = join( ' ', map { name_or_number( group_name($_), $_ ) } @groups ) . "\n";

	output_is( [ '-G' ],             $numbers, $hash_todo );
	output_is( [ '-Gn' ],            $names,   $hash_todo );
	output_is( [ '-G', '-n' ],       $names,   $hash_todo );
	};

subtest '-p' => sub {
	my $login = getlogin();
	plan skip_all => 'getlogin() fails here, so id -p would fail too'
		unless defined $login and length $login;

	my $expected = '';
	$expected .= "login\t$login\n"
		unless defined $user_name and $user_name eq $login;
	$expected .= "uid\t" . name_or_number( $user_name, $ruid ) . "\n";
	$expected .= "euid\t" . name_or_number( user_name($euid), $euid ) . "\n"
		if $euid != $ruid;
	$expected .= "rgid\t" . name_or_number( group_name($rgid), $rgid ) . "\n"
		if $rgid != $egid;
	$expected .= "groups\t"
		. join( ' ', map { name_or_number( group_name($_), $_ ) } @groups )
		. "\n";

	my $todo = 'bin/id separates the labels with a space instead of a tab';
	$todo .= ' and always shows rgid' if $rgid == $egid;
	$todo .= "; $hash_todo";

	output_is( [ '-p' ],             $expected, $todo );

	# -n means nothing to -p, but is not an error
	output_is( [ '-p', '-n' ],       $expected, $todo );
	};

subtest '-P' => sub {
	my @pw = getpwuid($ruid);
	plan skip_all => "no passwd entry for uid $ruid" unless @pw;

	my $expected = pline(@pw);

	output_is( [ '-P' ],             $expected, '-P is not supported' );

	# -r means nothing to -P, but is not an error
	output_is( [ '-P', '-r' ],       $expected, '-P is not supported' );
	};

# dir() and shell() use getpwuid(getuid()), the real uid
subtest '-d and -s' => sub {
	my @pw = getpwuid($ruid);
	plan skip_all => "no passwd entry for uid $ruid" unless @pw;

	output_is( [ '-d' ],             "$pw[7]\n", '-d is not supported' );
	output_is( [ '-s' ],             "$pw[8]\n", '-s is not supported' );
	output_is( [ '-a', '-d' ],       "$pw[7]\n", '-d is not supported' );
	};

done_testing();

# Run id with ARGS and check that it succeeds with EXPECTED on stdout
# and nothing on stderr.
sub output_is {
	my( $args, $expected, $todo ) = @_;

	subtest "id @$args" => sub {
		my $r = run_command( $program, $args );

		local $TODO = $todo;
		is newlines( $r->{stdout} ), $expected, 'stdout matches';
		is $r->{stderr}, '', 'nothing on stderr';
		is $r->{exit}, 0, 'exit status is 0';
		};
	}

# The passwd line that pline() prints for -P:
#
#	name:passwd:uid:gid:class:change:expire:gecos:dir:shell
#
# Perl's getpw* return pw_class in $comment, pw_change in $quota, and
# pw_expire in $expire on the systems that have them (the d_pwclass,
# d_pwchange, and d_pwexpire Config values). Elsewhere, id should show
# an empty class and 0 for the times.
sub pline {
	my( $name, $passwd, $uid, $gid, $quota, $comment, $gcos, $dir, $shell, $expire ) = @_;

	my $class  = $Config{d_pwclass}  ? $comment : '';
	my $change = $Config{d_pwchange} ? $quota   : 0;
	$expire    = 0 unless $Config{d_pwexpire};

	join( ':',
		map { defined $_ ? $_ : '' }
		$name, $passwd, $uid, $gid,
		$class, ( $change || 0 ), ( $expire || 0 ),
		$gcos, $dir, $shell
		) . "\n";
	}

sub adjacent_unique {
	my @unique;
	foreach my $id ( @_ ) {
		push @unique, $id unless @unique and $unique[-1] == $id;
		}
	return @unique;
	}

sub user_name  { my $name = getpwuid( $_[0] ); $name }
sub group_name { my $name = getgrgid( $_[0] ); $name }

sub name_or_number { defined $_[0] ? $_[0] : $_[1] }

sub paren { defined $_[0] ? "($_[0])" : '' }

sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r\n/\n/g;
	return $text;
	}
