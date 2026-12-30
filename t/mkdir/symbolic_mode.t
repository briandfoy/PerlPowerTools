use strict;
use warnings;

use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

plan skip_all => 'Windows does not have these permissions' if $^O eq 'MSWin32';

my $program = 'bin/mkdir';
sanity_test($program);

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

# Symbolic modes start from a=rwx, not from the umask.
my @table = (
	# mode            after   label
	[ '700',          0700,  'octal mode' ],
	[ 'go-rwx',       0700,  'remove everything for group and other' ],
	[ 'a-w',          0555,  'remove for all' ],
	[ 'g-w,o-rwx',    0750,  'two clauses' ],
	[ 'u=rwx,go=',    0700,  'set group and other to nothing' ],
	[ 'u=rwx,g=rx,o=', 0750, 'set every class' ],
	[ 'a=rx',         0555,  'set all' ],
	[ 'go=rx',        0755,  'set two classes' ],
	[ 'u=rx',         0577,  'set the user and leave the others alone' ],
	[ '=rx',          0555,  'no who, so set all' ],
	[ '=',            0000,  'no who and no permissions, so clear all' ],
	[ '+t',           01777, 'sticky bit' ],
	);

foreach my $row ( @table ) {
	my( $mode, $after, $label ) = @$row;
	subtest "$mode: $label" => sub {
		my $target = catfile( $dir, 'target' . $n++ );
		my $result = run_mkdir( '-m', $mode, $target );
		is $result->{'exit'},   0,  'exit status is 0';
		is $result->{'stderr'}, '', 'no error output';
		is mode_of( $target ), sprintf( '%04o', $after ), 'directory has the right mode';
		chmod 0700, $target; # so File::Temp can remove it
		};
	}

subtest 'invalid mode' => sub {
	my $target = catfile( $dir, 'target' . $n++ );
	my $result = run_mkdir( '-m', 'u+q', $target );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Amkdir: invalid mode: u\+q$/m, 'error names the mode';
	};

done_testing();
