use strict;
use warnings;

use Cwd qw(getcwd);
use File::Spec::Functions qw(catdir catfile rel2abs);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

plan skip_all => 'Windows does not have these permissions' if $^O eq 'MSWin32';

# some of these run in another directory
my $program = rel2abs( catfile( 'bin', 'chmod' ) );
sanity_test($program);

my $dir = tempdir( CLEANUP => 1 );
my $n   = 0;

sub mode_of { sprintf '%04o', ( stat $_[0] )[2] & 07777 }

# Run the program with a umask of 022.
sub run_chmod {
	my( @args ) = @_;
	my $old_umask = umask 022;
	my $result = run_command( $program, \@args, '' );
	umask $old_umask;
	return $result;
	}

sub make_file {
	my( $path ) = @_;
	open my $fh, '>', $path or die "Could not create <$path>: $!";
	chmod 0644, $path or die "Could not chmod <$path>: $!";
	return $path;
	}

sub make_dir {
	my( $path ) = @_;
	mkdir $path or die "Could not make <$path>: $!";
	chmod 0755, $path or die "Could not chmod <$path>: $!";
	return $path;
	}

# Make a directory that has a file and a directory with another file, and
# next to it, a file and a directory that only the links in it lead to.
sub make_tree {
	my $top = make_dir( catdir( $dir, 'tree' . $n++ ) );
	my %path = ( top => $top );
	$path{'tree'}         = make_dir(  catdir(  $top, 'tree' ) );
	$path{'file'}         = make_file( catfile( $top, 'tree', 'file' ) );
	$path{'sub'}          = make_dir(  catdir(  $top, 'tree', 'sub' ) );
	$path{'sub_file'}     = make_file( catfile( $top, 'tree', 'sub', 'file' ) );
	$path{'outside'}      = make_file( catfile( $top, 'outside' ) );
	$path{'outside_dir'}  = make_dir(  catdir(  $top, 'outside_dir' ) );
	$path{'outside_file'} = make_file( catfile( $top, 'outside_dir', 'file' ) );
	return \%path;
	}

sub make_link {
	my( $target, $link ) = @_;
	symlink $target, $link or die "Could not link <$link> to <$target>: $!";
	return $link;
	}

my @usage = (
	# arguments          label
	[ [],                'no arguments' ],
	[ [ '644' ],         'a mode without a file' ],
	[ [ '-R', '644' ],   '-R and a mode without a file' ],
	[ [ '-H', '644', $dir ], '-H without -R' ],
	[ [ '-L', '644', $dir ], '-L without -R' ],
	[ [ '-P', '644', $dir ], '-P without -R' ],
	);

foreach my $row ( @usage ) {
	my( $args, $label ) = @$row;
	subtest "usage: $label" => sub {
		my $result = run_chmod( @$args );
		is   $result->{'exit'},   1,  'exit status is 1';
		is   $result->{'stderr'}, '', 'no error output';
		like $result->{'stdout'}, qr/\Ausage: chmod /, 'shows the usage';
		};
	}

subtest 'unknown option' => sub {
	my $file   = make_file( catfile( $dir, 'file' . $n++ ) );
	my $result = run_chmod( '-q', '600', $file );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Achmod: invalid option -- 'q'$/m, 'error names the option';
	like $result->{'stdout'}, qr/\Ausage: chmod /, 'shows the usage';
	is   mode_of( $file ), '0644', 'mode did not change';
	};

my @octal = (
	# mode     after
	[ '0',     0000 ],
	[ '7',     0007 ],
	[ '70',    0070 ],
	[ '700',   0700 ],
	[ '0751',  0751 ],
	[ '4755', 04755 ],
	);

foreach my $row ( @octal ) {
	my( $mode, $after ) = @$row;
	subtest "octal mode $mode" => sub {
		my $file   = make_file( catfile( $dir, 'file' . $n++ ) );
		my $result = run_chmod( $mode, $file );
		is $result->{'exit'},   0,  'exit status is 0';
		is $result->{'stdout'}, '', 'no output';
		is $result->{'stderr'}, '', 'no error output';
		is mode_of( $file ), sprintf( '%04o', $after ), 'file has the right mode';
		};
	}

foreach my $mode ( '00644', '648', '8' ) {
	subtest "invalid mode $mode" => sub {
		my $file   = make_file( catfile( $dir, 'file' . $n++ ) );
		my $result = run_chmod( $mode, $file );
		is   $result->{'exit'},   1, 'exit status is 1';
		like $result->{'stderr'}, qr/\Achmod: invalid mode: '$mode'$/m, 'error names the mode';
		is   mode_of( $file ), '0644', 'mode did not change';
		};
	}

subtest 'several files' => sub {
	my @files  = map { make_file( catfile( $dir, 'file' . $n++ ) ) } 1 .. 3;
	my $result = run_chmod( '600', @files );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is_deeply [ map { mode_of( $_ ) } @files ], [ ('0600') x 3 ], 'each file has the right mode';
	};

subtest 'missing file' => sub {
	my $missing = catfile( $dir, 'missing' );
	my @files   = map { make_file( catfile( $dir, 'file' . $n++ ) ) } 1 .. 2;
	my $result  = run_chmod( '600', $files[0], $missing, $files[1] );
	is   $result->{'exit'},   1, 'exit status is 1';
	is   $result->{'stderr'}, "chmod: '$missing' does not exist\n", 'error names the file';
	is_deeply [ map { mode_of( $_ ) } @files ], [ ('0600') x 2 ], 'the other files have the right mode';
	};

subtest '-- before a mode that starts with a -' => sub {
	my $file   = make_file( catfile( $dir, 'file' . $n++ ) );
	my $result = run_chmod( '--', '-r', $file );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $file ), '0200', 'file has the right mode';
	};

subtest 'a link without -R changes the file it leads to' => sub {
	my $file   = make_file( catfile( $dir, 'file' . $n++ ) );
	my $link   = make_link( $file, catfile( $dir, 'link' . $n++ ) );
	my $result = run_chmod( '600', $link );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $file ), '0600', 'file has the right mode';
	};

subtest 'directory without -R' => sub {
	my $path   = make_tree();
	my $result = run_chmod( '700', $path->{'tree'} );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $path->{'tree'} ), '0700', 'directory has the right mode';
	is mode_of( $path->{'file'} ), '0644', 'file in the directory did not change';
	is mode_of( $path->{'sub'} ),  '0755', 'directory in the directory did not change';
	};

subtest '-R with an octal mode' => sub {
	my $path   = make_tree();
	my $result = run_chmod( '-R', '700', $path->{'tree'} );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	foreach my $name ( qw(tree file sub sub_file) ) {
		is mode_of( $path->{$name} ), '0700', "$name has the right mode";
		}
	is mode_of( $path->{'outside'} ), '0644', 'file next to the directory did not change';
	};

subtest '-R with a symbolic mode' => sub {
	my $path   = make_tree();
	my $result = run_chmod( '-R', 'go=,u+X', $path->{'tree'} );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	foreach my $name ( qw(tree sub) ) {
		is mode_of( $path->{$name} ), '0700', "$name has the right mode";
		}
	foreach my $name ( qw(file sub_file) ) {
		is mode_of( $path->{$name} ), '0600', "$name has the right mode";
		}
	};

# The last one of -H, -L, and -P is the one that counts.
foreach my $options ( '-R', '-RP', '-RLP' ) {
	subtest "$options does not follow links" => sub {
		my $path = make_tree();
		make_link( $path->{'outside'},     catfile( $path->{'tree'}, 'link' ) );
		make_link( $path->{'outside_dir'}, catfile( $path->{'tree'}, 'dir_link' ) );

		my $result = run_chmod( $options, '700', $path->{'tree'} );
		is $result->{'exit'},   0,  'exit status is 0';
		is $result->{'stderr'}, '', 'no error output';
		is mode_of( $path->{'sub_file'} ),     '0700', 'file in the directory has the right mode';
		is mode_of( $path->{'outside_file'} ), '0644', 'file in the linked directory did not change';
		is mode_of( $path->{'outside'} ),     '0644', 'linked file did not change';
		is mode_of( $path->{'outside_dir'} ), '0755', 'linked directory did not change';
		};
	}

foreach my $options ( '-RL', '-RPL' ) {
	subtest "$options follows links" => sub {
		my $path = make_tree();
		make_link( $path->{'outside'},     catfile( $path->{'tree'}, 'link' ) );
		make_link( $path->{'outside_dir'}, catfile( $path->{'tree'}, 'dir_link' ) );

		my $result = run_chmod( $options, '700', $path->{'tree'} );
		is $result->{'exit'},   0,  'exit status is 0';
		is $result->{'stderr'}, '', 'no error output';
		foreach my $name ( qw(sub_file outside outside_dir outside_file) ) {
			is mode_of( $path->{$name} ), '0700', "$name has the right mode";
			}
		};
	}

subtest '-RH follows a link in the arguments' => sub {
	my $path   = make_tree();
	my $link   = make_link( $path->{'outside_dir'}, catfile( $path->{'top'}, 'dir_link' ) );
	my $result = run_chmod( '-RH', '700', $link );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $path->{'outside_dir'} ), '0700', 'linked directory has the right mode';
	is mode_of( $path->{'outside_file'} ), '0700', 'file in the linked directory has the right mode';
	};

subtest '-RH follows a link to a link' => sub {
	my $path   = make_tree();
	my $first  = make_link( $path->{'outside_dir'}, catfile( $path->{'top'}, 'first' ) );
	my $second = make_link( 'first', catfile( $path->{'top'}, 'second' ) );
	my $result = run_chmod( '-RH', '700', $second );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $path->{'outside_dir'} ),  '0700', 'linked directory has the right mode';
	is mode_of( $path->{'outside_file'} ), '0700', 'file in the linked directory has the right mode';
	};

subtest '-RH follows a link to a file' => sub {
	my $path   = make_tree();
	my $link   = make_link( $path->{'outside'}, catfile( $path->{'top'}, 'link' ) );
	my $result = run_chmod( '-RH', '700', $link );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $path->{'outside'} ), '0700', 'linked file has the right mode';
	};

subtest '-RH with a link in the current directory' => sub {
	my $path = make_tree();
	make_link( 'outside_dir', catfile( $path->{'top'}, 'dir_link' ) );

	my $start_dir = getcwd();
	chdir $path->{'top'} or die "Could not change to <$path->{'top'}>: $!";
	my $result = run_chmod( '-RH', '700', 'dir_link' );
	chdir $start_dir or die "Could not change to <$start_dir>: $!";

	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $path->{'outside_dir'} ),  '0700', 'linked directory has the right mode';
	is mode_of( $path->{'outside_file'} ), '0700', 'file in the linked directory has the right mode';
	};

subtest 'a link that leads nowhere' => sub {
	my $path = make_tree();
	make_link( 'missing', catfile( $path->{'tree'}, 'link' ) );

	my $result = run_chmod( '-R', '700', $path->{'tree'} );
	is $result->{'exit'},   0,  '-R exit status is 0';
	is $result->{'stderr'}, '', '-R has no error output';

	$result = run_chmod( '-RL', '700', $path->{'tree'} );
	is   $result->{'exit'},   1, '-RL exit status is 1';
	like $result->{'stderr'}, qr/\Achmod: 'link' does not exist$/m, '-RL error names the link';
	};

subtest '-RH does not follow other links' => sub {
	my $path = make_tree();
	make_link( $path->{'outside_dir'}, catfile( $path->{'tree'}, 'dir_link' ) );

	my $result = run_chmod( '-RH', '700', $path->{'tree'} );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $path->{'sub_file'} ),     '0700', 'file in the directory has the right mode';
	is mode_of( $path->{'outside_file'} ), '0644', 'file in the linked directory did not change';
	};

done_testing();
