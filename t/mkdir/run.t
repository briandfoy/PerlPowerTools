use strict;
use warnings;

use File::Spec::Functions qw(catdir catfile rel2abs);
use File::Temp qw(tempdir);
use Cwd qw(getcwd);
use Test::More;

require './t/lib/common.pl';

# some of these run in another directory
my $program = rel2abs( catfile( 'bin', 'mkdir' ) );
sanity_test($program);

my $has_modes = $^O ne 'MSWin32';

my $dir = tempdir( CLEANUP => 1 );
my $n   = 0;

sub mode_of { sprintf '%04o', ( stat $_[0] )[2] & 07777 }

# Run the program with a umask of 022.
sub run_mkdir {
	my( @args ) = @_;
	my $old_umask = umask 022;
	my $result = run_command( $program, \@args, '' );
	umask $old_umask;
	return $result;
	}

my @usage = (
	# arguments          label
	[ [],                'no arguments' ],
	[ [ '-p' ],          '-p without a directory' ],
	[ [ '-m', '700' ],   'a mode without a directory' ],
	[ [ '-q', 'dir' ],   'unknown option' ],
	);

foreach my $row ( @usage ) {
	my( $args, $label ) = @$row;
	subtest "usage: $label" => sub {
		my $result = run_mkdir( @$args );
		is   $result->{'exit'},   2,  'exit status is 2';
		is   $result->{'stdout'}, '', 'no output';
		like $result->{'stderr'}, qr/^usage: mkdir /m, 'shows the usage';
		};
	}

subtest '--version' => sub {
	my $result = run_mkdir( '--version' );
	is   $result->{'exit'},   0,  'exit status is 0';
	is   $result->{'stderr'}, '', 'no error output';
	like $result->{'stdout'}, qr/\Amkdir version [0-9.]+/, 'shows the version';
	};

subtest 'one directory' => sub {
	my $target = catdir( $dir, 'target' . $n++ );
	my $result = run_mkdir( $target );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stdout'}, '', 'no output';
	is $result->{'stderr'}, '', 'no error output';
	ok -d $target, 'made the directory';

	SKIP: {
		skip 'Windows does not have these permissions', 1 unless $has_modes;
		is mode_of( $target ), '0755', 'the umask limits the default mode';
		}
	};

subtest 'several directories, one inside another' => sub {
	my $first   = catdir( $dir, 'target' . $n++ );
	my $second  = catdir( $dir, 'target' . $n++ );
	my @targets = ( $first, catdir( $first, 'inside' ), $second );
	my $result  = run_mkdir( @targets );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	foreach my $target ( @targets ) {
		ok -d $target, "made $target";
		}
	};

subtest 'directory already exists' => sub {
	my $exists = catdir( $dir, 'target' . $n++ );
	my $target = catdir( $dir, 'target' . $n++ );
	mkdir $exists or die "Could not make <$exists>: $!";

	my $result = run_mkdir( $exists, $target );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Amkdir: cannot create directory '\Q$exists\E': ./, 'error names the directory';
	ok   -d $target, 'made the other directory';
	};

subtest 'missing parent' => sub {
	my $parent = catdir( $dir, 'target' . $n++ );
	my $target = catdir( $parent, 'inside' );
	my $result = run_mkdir( $target );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Amkdir: cannot create directory '\Q$target\E': ./, 'error names the directory';
	ok ! -e $parent, 'did not make the parent';
	};

subtest 'empty mode' => sub {
	my $target = catdir( $dir, 'target' . $n++ );
	my $result = run_mkdir( '-m', '', $target );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Amkdir: invalid mode/, 'error is about the mode';
	ok ! -e $target, 'did not make the directory';
	} if $has_modes; # and Windows drops empty arguments

subtest '-p' => sub {
	my $parent = catdir( $dir, 'target' . $n++ );
	my @paths  = ( $parent, catdir( $parent, 'one' ), catdir( $parent, 'one', 'two' ) );

	my $result = run_mkdir( '-p', $paths[-1] );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	foreach my $path ( @paths ) {
		ok -d $path, "made $path";
		}

	SKIP: {
		skip 'Windows does not have these permissions', 3 unless $has_modes;
		foreach my $path ( @paths ) {
			is mode_of( $path ), '0755', "the umask limits the mode of $path";
			}
		}

	$result = run_mkdir( '-p', $paths[-1] );
	is $result->{'exit'},   0,  'exit status is 0 when they are already there';
	is $result->{'stderr'}, '', 'no error output when they are already there';
	};

subtest '-p with a relative path' => sub {
	my $target    = catdir( 'relative', 'one', 'two' );
	my $start_dir = getcwd();

	chdir $dir or die "Could not change to <$dir>: $!";
	my $result = run_mkdir( '-p', $target );
	chdir $start_dir or die "Could not change to <$start_dir>: $!";

	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	ok -d catdir( $dir, $target ), 'made the directories';
	};

subtest '-p with a file in the way' => sub {
	my $file = catfile( $dir, 'target' . $n++ );
	open my $fh, '>', $file or die "Could not create <$file>: $!";
	my $target = catdir( $dir, 'target' . $n++ );

	my $result = run_mkdir( '-p', catdir( $file, 'inside' ), $target );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Amkdir: cannot create directory '\Q$file\E': ./, 'error names the file';
	ok   -f $file,   'the file is still there';
	ok   -d $target, 'made the other directory';
	};

subtest '-p and -m' => sub {
	plan skip_all => 'Windows does not have these permissions' unless $has_modes;

	my $parent = catdir( $dir, 'target' . $n++ );
	my $target = catdir( $parent, 'inside' );
	my $result = run_mkdir( '-p', '-m', '700', $target );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $parent ), '0755', '-m does not change the parent';
	is mode_of( $target ), '0700', 'the directory has the right mode';
	};

subtest '-p and -m with extra slashes' => sub {
	plan skip_all => 'Windows does not have these permissions' unless $has_modes;

	my $parent = catdir( $dir, 'target' . $n++ );
	my $result = run_mkdir( '-p', '-m', '700', "$parent//inside//" );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $parent ), '0755', '-m does not change the parent';
	is mode_of( catdir( $parent, 'inside' ) ), '0700', 'the directory has the right mode';
	};

subtest '-p and -m with a relative path' => sub {
	plan skip_all => 'Windows does not have these permissions' unless $has_modes;

	my $parent    = 'target' . $n++;
	my $start_dir = getcwd();

	chdir $dir or die "Could not change to <$dir>: $!";
	my $result = run_mkdir( '-p', '-m', '700', catdir( $parent, 'inside' ) );
	chdir $start_dir or die "Could not change to <$start_dir>: $!";

	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';

	is mode_of( catdir( $dir, $parent ) ), '0755', '-m does not change the parent';
	is mode_of( catdir( $dir, $parent, 'inside' ) ), '0700', 'the directory has the right mode';
	};

done_testing();
