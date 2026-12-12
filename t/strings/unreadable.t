use strict;
use warnings;

use File::Spec;
use File::Temp qw(tempdir);
use IPC::Run3 qw(run3);
use Test::More;

require './t/lib/common.pl';

# A file that strings can't read. FreeBSD's elftoolchain strings
# reports it with warnx("'%s': %s", name, strerror(errno)), goes on to
# the next file, and exits 1. This expected output was derived from
# contrib/elftoolchain/strings/strings.c (freebsd-src commit 5eac9c1),
# not captured from a binary. A file can't be made unreadable this way
# on Windows or for root, so those skip.

our $TODO;

my $program = 'bin/strings';

sanity_test($program);

my $dir        = tempdir( CLEANUP => 1 );
my $unreadable = File::Spec->catfile( $dir, 'unreadable.bin' );
my $readable   = File::Spec->catfile( $dir, 'readable.bin' );

foreach my $file ( $unreadable, $readable ) {
	open my $fh, '>:raw', $file or die "Could not open <$file>: $!";
	print {$fh} "\0readable string\0";
	close $fh;
	}
chmod 0000, $unreadable;

SKIP: {
	skip 'Windows does not make files unreadable with chmod', 3 if $^O eq 'MSWin32';
	skip 'root can read the file anyway', 3 if -r $unreadable;

	run3(
		[ $^X, $program, $unreadable, $readable ],
		\'', \my $stdout, \my $stderr,
		);
	my $exit = $? >> 8;

	is $exit, 1, 'exit status is 1';

	local $TODO = 'bin/strings stops at the first file it cannot open instead of going on to the rest, and its message differs';
	is $stdout, "readable string\n", 'strings in the readable file still print';
	is $stderr, "strings: '$unreadable': Permission denied\n", 'stderr has the message';
	}

chmod 0600, $unreadable;

done_testing();
