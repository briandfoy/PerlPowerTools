use strict;
use warnings;

use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

plan skip_all => 'Windows does not have these permissions' if $^O eq 'MSWin32';

my $program = 'bin/chmod';
sanity_test($program);

my $dir = tempdir( CLEANUP => 1 );
my $n   = 0;

sub mode_of { sprintf '%04o', ( stat $_[0] )[2] & 07777 }

# Make a file or directory with exactly MODE, no matter what the umask is.
sub make_target {
	my( $type, $mode ) = @_;
	my $path = catfile( $dir, 'target' . $n++ );
	if( $type eq 'dir' ) {
		mkdir $path or die "Could not make <$path>: $!";
		}
	else {
		open my $fh, '>', $path or die "Could not create <$path>: $!";
		close $fh;
		}
	chmod $mode, $path or die "Could not chmod <$path>: $!";
	return $path;
	}

my @table = (
	# mode               umask type    before after  label
	[ '640',              022, 'file', 0644, 0640,  'octal mode' ],
	[ 'u+x',              022, 'file', 0644, 0744,  'add for the user' ],
	[ 'go-r',             022, 'file', 0644, 0600,  'remove for group and other' ],
	[ 'a+x',              022, 'file', 0644, 0755,  'add for all' ],
	[ 'g-w,o-r',          022, 'file', 0664, 0640,  'two clauses' ],
	[ 'u+x-w',            022, 'file', 0644, 0544,  'two actions in one clause' ],
	[ '+x',               022, 'file', 0644, 0755,  'no who, and the umask allows it' ],
	[ '+w',               022, 'file', 0444, 0644,  'no who, and the umask limits it' ],
	[ 'a+w',              022, 'file', 0444, 0666,  'the umask does not limit a' ],
	[ 'u=rwx,go=rx',      022, 'file', 0600, 0755,  'set every class' ],
	[ 'a=r',              022, 'file', 0777, 0444,  'set all' ],
	[ 'u=rw,g=r,o=',      022, 'file', 0777, 0640,  'set other to nothing' ],
	[ 'u=rwx',            022, 'file', 0644, 0744,  'set the user and leave the others alone' ],
	[ 'g=r',              022, 'file', 0777, 0747,  'set the group and leave the others alone' ],
	[ 'ug=r',             022, 'file', 0777, 0447,  'set two classes and leave the other alone' ],
	[ 'u=rw,g+w',         022, 'file', 0644, 0664,  'set one class and add to another' ],
	[ '=r',               022, 'file', 0755, 0444,  'no who, so set all' ],
	[ '=',                022, 'file', 0777, 0000,  'no who and no permissions, so clear all' ],
	[ '=,u+r',            022, 'file', 0777, 0400,  'clear all, then add for the user' ],
	[ 'g=rx',             022, 'file', 04755, 04755, 'setting the group leaves setuid alone' ],
	[ 'u=rx',             022, 'file', 04755, 0555,  'setting the user clears setuid' ],
	[ 'g=u',              022, 'file', 0754, 0774,  'set the group to the user bits' ],
	[ 'g+u',              022, 'file', 0644, 0664,  'copy the user bits to the group' ],
	[ 'a+X',              022, 'file', 0600, 0600,  'X on a file with no execute bit' ],
	[ 'a+X',              022, 'file', 0700, 0711,  'X on a file with an execute bit' ],
	[ 'u+x,a+X',          022, 'file', 0600, 0700,  'X looks at the original mode' ],
	[ 'a+X',              022, 'dir',  0600, 0711,  'X on a directory' ],
	[ 'u+s',              022, 'file', 0755, 04755, 'setuid' ],
	[ '+t',               022, 'dir',  0755, 01755, 'sticky bit' ],
	);

foreach my $row ( @table ) {
	my( $mode, $umask, $type, $before, $after, $label ) = @$row;
	subtest "$mode: $label" => sub {
		my $path = make_target( $type, $before );

		my $old_umask = umask $umask;
		my $result = run_command( $program, [ $mode, $path ], '' );
		umask $old_umask;

		is $result->{'exit'},   0,  'exit status is 0';
		is $result->{'stderr'}, '', 'no error output';
		is mode_of( $path ), sprintf( '%04o', $after ), 'file has the right mode';
		};
	}

subtest 'invalid mode' => sub {
	my $path   = make_target( 'file', 0644 );
	my $result = run_command( $program, [ 'u+q', $path ], '' );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Achmod: invalid mode: 'u\+q'$/m, 'error names the mode';
	is   mode_of( $path ), '0644', 'mode did not change';
	};

done_testing();
