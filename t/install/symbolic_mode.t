use strict;
use warnings;

use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

plan skip_all => 'Windows does not have these permissions' if $^O eq 'MSWin32';

my $program = 'bin/install';
sanity_test($program);

# bin/install ignores -m when the OS name matches /Win/i, and these do
our $TODO;
my $ignores_mode = $^O =~ m/\A(?:darwin|cygwin)\z/
	? "install ignores -m on $^O" : undef;

my $dir = tempdir( CLEANUP => 1 );
my $n   = 0;

sub mode_of { sprintf '%04o', ( stat $_[0] )[2] & 07777 }

# Run the program with a umask of 022.
sub run_install {
	my( @args ) = @_;
	my $old_umask = umask 022;
	my $result = run_command( $program, \@args, '' );
	umask $old_umask;
	return $result;
	}

my $source = catfile( $dir, 'source' );
open my $fh, '>', $source or die "Could not create <$source>: $!";
print {$fh} "some text\n";
close $fh;
chmod 0644, $source or die "Could not chmod <$source>: $!";

my @files = (
	# mode            after  label
	[ '600',          0600, 'octal mode' ],
	[ 'u=rwx,go=rx',  0755, 'set every class' ],
	[ 'a=r',          0444, 'set all' ],
	[ 'u=rw,g=r,o=',  0640, 'set other to nothing' ],
	[ 'u+x',          0744, 'add to the mode of the source' ],
	[ 'go-r',         0600, 'remove from the mode of the source' ],
	);

foreach my $row ( @files ) {
	my( $mode, $after, $label ) = @$row;
	subtest "file, $mode: $label" => sub {
		my $target = catfile( $dir, 'target' . $n++ );
		my $result = run_install( '-m', $mode, $source, $target );
		is $result->{'exit'},   0,  'exit status is 0';
		is $result->{'stderr'}, '', 'no error output';
		local $TODO = $ignores_mode;
		is mode_of( $target ), sprintf( '%04o', $after ), 'file has the right mode';
		};
	}

my @dirs = (
	# mode            after  label
	[ '700',          0700, 'octal mode' ],
	[ 'u=rwx,go=',    0700, 'set every class' ],
	[ 'go-rx',        0700, 'remove from the default mode' ],
	[ 'g+w',          0775, 'add to the default mode' ],
	);

foreach my $row ( @dirs ) {
	my( $mode, $after, $label ) = @$row;
	subtest "directory, $mode: $label" => sub {
		my $target = catfile( $dir, 'target' . $n++ );
		my $result = run_install( '-d', '-m', $mode, $target );
		is $result->{'exit'},   0,  'exit status is 0';
		is $result->{'stderr'}, '', 'no error output';
		local $TODO = $ignores_mode;
		is mode_of( $target ), sprintf( '%04o', $after ), 'directory has the right mode';
		};
	}

subtest 'invalid mode' => sub {
	my $target = catfile( $dir, 'target' . $n++ );
	my $result = run_install( '-m', 'u+q', $source, $target );
	local $TODO = $ignores_mode;
	is   $result->{'exit'},   1, 'exit status is 1';
	like $result->{'stderr'}, qr/\Ainstall: invalid mode: u\+q$/m, 'error names the mode';
	};

done_testing();
