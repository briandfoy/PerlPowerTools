use strict;
use warnings;

use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

plan skip_all => 'Windows does not have named pipes in the file system'
	if $^O eq 'MSWin32';

my $program = 'bin/mkfifo';
sanity_test($program);

my $dir = tempdir( CLEANUP => 1 );
my $n   = 0;

sub mode_of { sprintf '%04o', ( stat $_[0] )[2] & 07777 }

# Symbolic modes start from a=rw, not from the umask.
my @table = (
	# mode            after  label
	[ '600',          0600, 'octal mode' ],
	[ 'go-rw',        0600, 'remove everything for group and other' ],
	[ 'a-w',          0444, 'remove for all' ],
	[ 'g-w,o-rw',     0640, 'two clauses' ],
	[ 'u=rw,go=',     0600, 'set group and other to nothing' ],
	[ 'u=rw,g=r,o=',  0640, 'set every class' ],
	[ 'a=r',          0444, 'set all' ],
	[ 'go=r',         0644, 'set two classes' ],
	[ 'u=r',          0466, 'set the user and leave the others alone' ],
	[ 'u+x',          0766, 'add for the user' ],
	);

foreach my $row ( @table ) {
	my( $mode, $after, $label ) = @$row;
	subtest "$mode: $label" => sub {
		my $target = catfile( $dir, 'target' . $n++ );

		my $old_umask = umask 022;
		my $result = run_command( $program, [ '-m', $mode, $target ], '' );
		umask $old_umask;

		is $result->{'exit'},   0,  'exit status is 0';
		is $result->{'stderr'}, '', 'no error output';
		ok -p $target, 'made a named pipe';
		is mode_of( $target ), sprintf( '%04o', $after ), 'pipe has the right mode';
		};
	}

done_testing();
