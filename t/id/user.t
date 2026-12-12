use strict;
use warnings;

use Config;
use Test::More;

require './t/lib/common.pl';

# id with a user argument reports on that user from the passwd and
# group databases, and never shows euid, egid, or a login line.
#
# The reference is FreeBSD's id, read from source, since there is no
# FreeBSD id to run here:
#
#	usr.bin/id/id.c  freebsd-src 92a533ed1d3c81a772815f90cc9aff9237a4429c
#	                 (2025-11-02, "id: Fix WITHOUT_AUDIT build")
#	usr.bin/id/id.1  freebsd-src e09104dfb76a36b65a64bd315bd1520941c4beed
#
# The formats come from who, id_print, group, pretty, pline, dir, and
# shell. FreeBSD and macOS agree on everything that macOS has, so those
# cases were also checked against macOS /usr/bin/id (shell_cmds, id.c
# 8.2 (Berkeley) 2/16/94) on Darwin 24.6.0, which printed:
#
#	id root      uid=0(root) gid=0(wheel) groups=0(wheel),1(daemon),2(kmem),...
#	id 0         (the same, since a number is a uid when no user has that name)
#	id -u root   0
#	id -un root  root
#	id -g root   0
#	id -gn root  wheel
#	id -ur root  0      (-r means nothing with a user)
#	id -G root   0 1 2 3 4 5 8 9 12 20 29 ...
#	id -p root   uid<TAB>root
#	             groups<TAB>wheel daemon kmem ...
#	id -P root   root:*:0:0::0:0:System Administrator:/var/root:/bin/sh
#	id root daemon   (the same as id root; id ignores extra arguments)
#	id -u root -n    0  (options stop at the user, so -n is extra)
#	id NOSUCH    "id: NOSUCH: no such user" on stderr, exit 1
#	id ''        "id: : no such user" on stderr, exit 1
#
# From the FreeBSD source only: -d and -s print the user's pw_dir and
# pw_shell (dir() and shell()), and an unknown user with them is the
# same "no such user" error, since who() runs first.
#
# The values depend on the system, so the expected output comes from
# Perl's getpwnam, getgrgid, and getgrent. FreeBSD id gets the group
# list from getgrouplist(pw_name, pw_gid): the primary group first,
# then each group that lists the user as a member, without duplicates.
# id.1 says -G's groups are "in no particular order", and the order
# after the first depends on the group database, so these tests check
# that the primary group is first and compare the rest as a set. That
# the primary group comes first is from getgrouplist(3) and macOS's
# output; the FreeBSD libc source for it was not read. macOS uses
# getgrouplist_2, which also follows nested directory groups that
# getgrent does not see, so its list can be longer.

our $TODO;

my $program = 'bin/id';

# Windows Perl dies with "unimplemented" for these. t/id/usage.t still
# runs there.
plan skip_all => "this platform has no user and group database ($^O)"
	unless eval { my @pw = getpwnam('root'); my @gr = getgrgid(0); 1 };

my @root = getpwnam('root');
plan skip_all => 'there is no root user here' unless @root;

sanity_test($program);

my( $user, $uid, $gid ) = @root[0, 2, 3];
my @groups = grouplist( $user, $gid );

my $order_todo = 'bin/id puts the groups in a hash, so their order is random';

subtest 'default format' => sub {
	my $prefix = "uid=$uid" . paren( user_name($uid) ) . " gid=$gid" . paren( group_name($gid) );
	my @entries = map { $_ . paren( group_name($_) ) } @groups;

	foreach my $args ( [ $user ], [ $uid ], [ '--', $user ], [ '-a', $user ], [ $user, 'daemon' ] ) {
		my $todo = $args->[-1] eq 'daemon' ? 'bin/id does not allow a second user argument' : undef;

		subtest "id @$args" => sub {
			my $r = run_command( $program, $args );

			local $TODO = $todo;
			is $r->{exit}, 0, 'exit status is 0';
			is $r->{stderr}, '', 'nothing on stderr';

			my $stdout = newlines( $r->{stdout} );
			ok $stdout =~ s/\A\Q$prefix\E groups=//, 'starts with uid and gid'
				or diag( "Got <$stdout>" );
			ok $stdout =~ s/\n\z//, 'ends with a newline';
			list_ok( [ split /,/, $stdout ], \@entries );
			};
		}
	};

subtest '-u and -g' => sub {
	output_is( [ '-u', $user ],             "$uid\n" );
	output_is( [ '-u', $uid ],              "$uid\n" );
	output_is( [ '-ur', $user ],            "$uid\n" );
	output_is( [ '-un', $user ],            "$user\n" );
	output_is( [ '-unr', $user ],           "$user\n" );
	output_is( [ '-u', $user, 'daemon' ],   "$uid\n", 'bin/id does not allow a second user argument' );

	# options stop at the first argument, so this -n is an extra
	# argument that id ignores
	output_is( [ '-u', $user, '-n' ],       "$uid\n", 'bin/id does not allow a second user argument' );

	output_is( [ '-g', $user ],             "$gid\n" );
	output_is( [ '-gr', $user ],            "$gid\n" );
	output_is( [ '-gn', $user ],            name_or_number( group_name($gid), $gid ) . "\n" );
	};

subtest '-G' => sub {
	my @names = map { name_or_number( group_name($_), $_ ) } @groups;

	foreach my $case ( [ [ '-G', $user ], \@groups ], [ [ '-Gn', $user ], \@names ] ) {
		my( $args, $expected ) = @$case;

		subtest "id @$args" => sub {
			my $r = run_command( $program, $args );
			is $r->{exit}, 0, 'exit status is 0';
			is $r->{stderr}, '', 'nothing on stderr';

			my $stdout = newlines( $r->{stdout} );
			ok $stdout =~ s/\n\z//, 'ends with a newline';
			list_ok( [ split / /, $stdout ], $expected );
			};
		}
	};

subtest '-p' => sub {
	my @names = map { name_or_number( group_name($_), $_ ) } @groups;

	subtest "id -p $user" => sub {
		my $r = run_command( $program, [ '-p', $user ] );
		is $r->{exit}, 0, 'exit status is 0';
		is $r->{stderr}, '', 'nothing on stderr';

		# Without the right first two lines, the rest makes no sense
		local $TODO = 'bin/id separates the labels with a space and adds an rgid line';
		my $stdout = newlines( $r->{stdout} );
		ok $stdout =~ s/\Auid\t\Q$user\E\ngroups\t//, 'starts with the uid line and groups label'
			or diag( "Got <$stdout>" );
		ok $stdout =~ s/\n\z//, 'ends with a newline';
		list_ok( [ split / /, $stdout ], \@names );
		};
	};

subtest '-P' => sub {
	output_is( [ '-P', $user ], pline(@root), '-P is not supported' );
	output_is( [ '-P', $uid ],  pline(@root), '-P is not supported' );
	};

subtest '-d and -s' => sub {
	output_is( [ '-d', $user ],      "$root[7]\n", '-d is not supported' );
	output_is( [ '-d', $uid ],       "$root[7]\n", '-d is not supported' );
	output_is( [ '-s', $user ],      "$root[8]\n", '-s is not supported' );
	};

subtest 'no such user' => sub {
	my $name = 'nosuchuser';
	$name .= 'x' while defined getpwnam($name);

	my $number = 4000000;
	$number++ while defined getpwuid($number) or defined getpwnam($number);

	foreach my $args ( [ $name ], [ $number ], [ '' ], [ '-u', $name ], [ '-Gn', $name ], [ '-p', $name ] ) {
		my $who = $args->[-1];
		subtest "id @$args" => sub {
			my $r = run_command( $program, $args );
			is $r->{exit}, 1, 'exit status is 1';
			is $r->{stdout}, '', 'nothing on stdout';

			local $TODO = 'bin/id says "No such user" instead of "no such user"';
			is newlines( $r->{stderr} ), "id: $who: no such user\n", 'error message';
			};
		}

	foreach my $option ( qw(-P -d -s) ) {
		subtest "id $option $name" => sub {
			my $r = run_command( $program, [ $option, $name ] );

			local $TODO = "$option is not supported";
			is $r->{exit}, 1, 'exit status is 1';
			is $r->{stdout}, '', 'nothing on stdout';
			is newlines( $r->{stderr} ), "id: $name: no such user\n", 'error message';
			};
		}
	};

done_testing();

# The first item of GOT is the first item of EXPECTED, GOT has no
# duplicates, and GOT and EXPECTED have the same items.
sub list_ok {
	my( $got, $expected ) = @_;

	subtest 'group list' => sub {
		{
		local $TODO = $order_todo;
		is $got->[0], $expected->[0], 'primary group is first';
		}

		my %seen;
		my @duplicates = grep { $seen{$_}++ } @$got;
		is scalar @duplicates, 0, 'no duplicates'
			or diag( "Duplicates: @duplicates" );

		is_deeply [ sort @$got ], [ sort @$expected ], 'same groups'
			or diag( "Got <@$got>\nExpected <@$expected>" );
		};
	}

# What getgrouplist(3) gives for USER with primary group GID: GID, then
# the groups that list USER as a member, without duplicates.
sub grouplist {
	my( $user, $gid ) = @_;

	my @list = ( $gid );
	my %seen = ( $gid => 1 );

	setgrent();
	while( my( $name, $passwd, $group_id, $members ) = getgrent() ) {
		next unless grep { $_ eq $user } split ' ', ( defined $members ? $members : '' );
		push @list, $group_id unless $seen{$group_id}++;
		}
	endgrent();

	return @list;
	}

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

# The passwd line that pline() prints for -P. See t/id/process.t.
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
