use strict;
use warnings;

use File::Basename qw(basename);
use File::Spec::Functions qw(catdir catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

my $program = 'bin/install';
sanity_test($program);

my $has_modes = $^O ne 'MSWin32';

# install -C runs this
my $has_cmp = $has_modes && system( 'cmp -s /dev/null /dev/null 2>/dev/null' ) == 0;

my $dir = tempdir( CLEANUP => 1 );
my $n   = 0;

my $old_time = 1_000_000_000;

sub mode_of  { sprintf '%04o', ( stat $_[0] )[2] & 07777 }
sub mtime_of { ( stat $_[0] )[9] }

sub next_path { catfile( $dir, 'target' . $n++ ) }

# Run the program with a umask of 022.
sub run_install {
	my( @args ) = @_;
	my $old_umask = umask 022;
	my $result = run_command( $program, \@args, '' );
	umask $old_umask;
	return $result;
	}

sub write_text {
	my( $path, $text ) = @_;
	open my $fh, '>', $path or die "Could not create <$path>: $!";
	print {$fh} $text;
	}

# Make a file that was last changed a long time ago
sub make_file {
	my( $path, $text ) = @_;
	write_text( $path, $text );
	utime $old_time, $old_time, $path or die "Could not set the time of <$path>: $!";
	return $path;
	}

sub make_dir {
	my( $path ) = @_;
	mkdir $path or die "Could not make <$path>: $!";
	return $path;
	}

sub text_of {
	my( $path ) = @_;
	open my $fh, '<', $path or return "Could not open <$path>: $!";
	local $/;
	my $text = <$fh>;
	return $text;
	}

my $source  = make_file( next_path(), "some text\n" );
my $source2 = make_file( next_path(), "other text\n" );

my @usage = (
	# arguments                      label
	[ [],                            'no arguments' ],
	[ [ '-q', $source, 'target' ],   'unknown option' ],
	[ [ '-d', '-C', 'target' ],      '-d with -C' ],
	[ [ '-d', '-c', 'target' ],      '-d with -c' ],
	[ [ '-d', '-D', 'target' ],      '-d with -D' ],
	[ [ '-d', '-p', 'target' ],      '-d with -p' ],
	);

foreach my $row ( @usage ) {
	my( $args, $label ) = @$row;
	subtest "usage: $label" => sub {
		my $result = run_install( @$args );
		is   $result->{'exit'},   1, 'exit status is 1';
		like $result->{'stdout'}, qr/\AUsage: install /, 'shows the usage';
		};
	}

subtest '--version' => sub {
	my $result = run_install( '--version' );
	is   $result->{'exit'},   0,  'exit status is 0';
	is   $result->{'stderr'}, '', 'no error output';
	like $result->{'stdout'}, qr/\Ainstall version [0-9.]+/, 'shows the version';
	};

subtest 'one file' => sub {
	my $target = next_path();
	my $result = run_install( $source, $target );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stdout'}, '', 'no output';
	is $result->{'stderr'}, '', 'no error output';
	is text_of( $target ), "some text\n", 'the text is the same';
	is text_of( $source ), "some text\n", 'the original is still there';

	SKIP: {
		skip 'Windows does not have these permissions', 1 unless $has_modes;
		is mode_of( $target ), '0755', 'file has the default mode';
		}
	};

subtest 'replace a file' => sub {
	my $target = make_file( next_path(), "old text\n" );
	my $result = run_install( '-c', $source, $target );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is text_of( $target ), "some text\n", 'the target has the new text';
	ok ! -e "$target.old", 'no backup without -b';
	};

subtest 'several files in a directory' => sub {
	my $target = make_dir( next_path() );
	my $result = run_install( $source, $source2, $target );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is text_of( catfile( $target, basename( $source  ) ) ), "some text\n",  'the first file is there';
	is text_of( catfile( $target, basename( $source2 ) ) ), "other text\n", 'the second file is there';
	};

subtest 'no destination' => sub {
	my $result = run_install( $source );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Ainstall: missing destination file operand after '\Q$source\E'/,
		'error names the file';
	};

subtest 'several files without a directory' => sub {
	my $target = next_path();
	my $result = run_install( $source, $source2, $target );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Ainstall: '\Q$target\E' is not a directory/, 'error names the target';
	ok ! -e $target, 'did not create the target';
	};

subtest 'missing file' => sub {
	my $missing = catfile( $dir, 'missing' );
	my $target  = make_dir( next_path() );
	my $result  = run_install( $missing, $source, $target );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Ainstall: copy failed: \Q$missing\E -> /, 'error names the file';
	is   text_of( catfile( $target, basename( $source ) ) ), "some text\n", 'the other file is there';
	};

subtest 'a directory instead of a file' => sub {
	my $not_file = make_dir( next_path() );
	my $target   = make_dir( next_path() );
	my $result   = run_install( $not_file, $source, $target );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Ainstall: ignoring directory '\Q$not_file\E'/, 'error names the directory';
	is   text_of( catfile( $target, basename( $source ) ) ), "some text\n", 'the other file is there';
	};

subtest '-b' => sub {
	my $target = next_path();
	my $result = run_install( '-b', $source, $target );
	is $result->{'exit'}, 0, 'exit status is 0 for a new file';
	ok ! -e "$target.old", 'no backup for a new file';

	$result = run_install( '-b', $source2, $target );
	is $result->{'exit'},   0,  'exit status is 0 for an existing file';
	is $result->{'stderr'}, '', 'no error output';
	is text_of( $target ),       "other text\n", 'the target has the new text';
	is text_of( "$target.old" ), "some text\n",  'the backup has the old text';
	};

subtest '-D' => sub {
	my $target = next_path();
	my $result = run_install( '-D', $source, $target );
	is   $result->{'exit'},   0, 'exit status is 0';
	like $result->{'stderr'}, qr/\Ainstall: copy \Q$source $target\E/, 'says what it copies';
	is   text_of( $target ), "some text\n", 'the text is the same';
	};

SKIP: {
	skip 'there is no cmp for install to use', 2 unless $has_cmp;

	subtest '-C' => sub {
		my $target = make_file( next_path(), "some text\n" );
		my $result = run_install( '-C', $source, $target );
		is $result->{'exit'},   0,  'exit status is 0 for the same text';
		is $result->{'stderr'}, '', 'no error output';
		is mtime_of( $target ), $old_time, 'did not copy the same text';

		$result = run_install( '-C', $source2, $target );
		is $result->{'exit'},   0,  'exit status is 0 for different text';
		is $result->{'stderr'}, '', 'no error output';
		is text_of( $target ), "other text\n", 'copied the different text';
		};

	subtest '-p' => sub {
		my $target = next_path();
		my $result = run_install( '-p', $source, $target );
		is $result->{'exit'},   0,  'exit status is 0';
		is $result->{'stderr'}, '', 'no error output';
		is text_of( $target ), "some text\n", 'the text is the same';

		is mtime_of( $target ), $old_time, 'the modification time is the same';
		};
	}

subtest '-d' => sub {
	my $parent = next_path();
	my @paths  = ( $parent, catdir( $parent, 'one' ), catdir( $parent, 'one', 'two' ) );
	my $other  = next_path();

	my $result = run_install( '-d', $paths[-1], $other );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	foreach my $path ( @paths, $other ) {
		ok -d $path, "made $path";
		}
	};

subtest '-d and -m' => sub {
	plan skip_all => 'Windows does not have these permissions' unless $has_modes;

	my $parent = next_path();
	my $target = catdir( $parent, 'inside' );
	my $result = run_install( '-d', '-m', '700', $target );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $parent ), '0755', '-m does not change the parent';

	is mode_of( $target ), '0700', 'the directory has the right mode';
	};

subtest '-d with a directory that is already there' => sub {
	my $exists = make_dir( next_path() );
	my $target = next_path();
	my $result = run_install( '-d', $exists, $target );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	ok -d $target, 'made the other directory';
	};

subtest 'user and group' => sub {
	plan skip_all => 'Windows does not have these users and groups' unless $has_modes;

	foreach my $row ( [ '-g', 'group' ], [ '-o', 'user' ] ) {
		my( $option, $label ) = @$row;
		my $target = next_path();
		my $result = run_install( $option, 'no-such-name', $source, $target );
		is   $result->{'exit'},   1, "exit status is 1 for an unknown $label";
		like $result->{'stderr'}, qr/\Ainstall: unknown $label `no-such-name'/, 'error has the name';
		ok ! -e $target, 'did not create the target';
		}

	# anyone can give a file to themself
	my $target = next_path();
	my $gid    = ( split ' ', $) )[0];
	my $result = run_install( '-o', $>, '-g', $gid, $source, $target );
	is $result->{'exit'},   0,  'exit status is 0 for the current user and group';
	is $result->{'stderr'}, '', 'no error output';
	my @stat = stat $target;
	is $stat[4], $>, 'the target has the right user';

	is $stat[5], $gid, 'the target has the right group';
	};

foreach my $option ( qw(-g -m -o) ) {
	subtest "empty argument for $option" => sub {
		plan skip_all => 'Windows drops empty arguments' unless $has_modes;
		my $target = next_path();
		my $result = run_install( $option, '', $source, $target );
		is   $result->{'exit'},   1, 'exit status is 1';
		like $result->{'stderr'}, qr/\Ainstall: invalid argument for option $option/, 'error names the option';
		ok ! -e $target, 'did not create the target';
		};
	}

done_testing();
