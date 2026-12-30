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

# Run the program with a umask of 022.
sub run_mkfifo {
	my( @args ) = @_;
	my $old_umask = umask 022;
	my $result = run_command( $program, \@args, '' );
	umask $old_umask;
	return $result;
	}

my @usage = (
	# arguments          label
	[ [],                'no arguments' ],
	[ [ '-m', '600' ],   'a mode without a file' ],
	[ [ '-q', 'pipe' ],  'unknown option' ],
	);

foreach my $row ( @usage ) {
	my( $args, $label ) = @$row;
	subtest "usage: $label" => sub {
		my $result = run_mkfifo( @$args );
		is   $result->{'exit'},   1,  'exit status is 1';
		is   $result->{'stdout'}, '', 'no output';
		like $result->{'stderr'}, qr/^mkfifo: \[-m mode\] filename/m, 'shows the usage';
		};
	}

subtest 'one pipe' => sub {
	my $target = catfile( $dir, 'target' . $n++ );
	my $result = run_mkfifo( $target );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stdout'}, '', 'no output';
	is $result->{'stderr'}, '', 'no error output';
	ok -p $target, 'made a named pipe';
	is mode_of( $target ), '0644', 'the umask limits the default mode';
	};

subtest 'the umask does not limit -m' => sub {
	my $target = catfile( $dir, 'target' . $n++ );
	my $result = run_mkfifo( '-m', '666', $target );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	is mode_of( $target ), '0666', 'pipe has the right mode';
	};

subtest 'several pipes' => sub {
	my @targets = map { catfile( $dir, 'target' . $n++ ) } 1 .. 3;
	my $result  = run_mkfifo( '-m', '600', @targets );
	is $result->{'exit'},   0,  'exit status is 0';
	is $result->{'stderr'}, '', 'no error output';
	foreach my $target ( @targets ) {
		ok -p $target, "$target is a named pipe";
		is mode_of( $target ), '0600', "$target has the right mode";
		}
	};

subtest 'file already exists' => sub {
	my( $before, $file, $after ) = map { catfile( $dir, 'target' . $n++ ) } 1 .. 3;
	open my $fh, '>', $file or die "Could not create <$file>: $!";

	my $result = run_mkfifo( $before, $file, $after );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Amkfifo: '\Q$file\E': ./, 'error names the file';
	ok   -f $file, 'the file is still there';
	ok   -p $before, 'made the pipe before it';
	ok   -p $after,  'made the pipe after it';
	};

subtest 'missing directory' => sub {
	my $target = catfile( $dir, 'missing', 'target' );
	my $result = run_mkfifo( $target );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Amkfifo: '\Q$target\E': ./, 'error names the file';
	};

subtest 'invalid mode' => sub {
	my $target = catfile( $dir, 'target' . $n++ );
	my $result = run_mkfifo( '-m', 'u+q', $target );
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Amkfifo: bad file mode: 'u\+q'$/m, 'error names the mode';
	ok ! -e $target, 'did not make the pipe';
	};

done_testing();
