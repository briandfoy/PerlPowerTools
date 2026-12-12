use strict;
use warnings;

use IPC::Run3 qw(run3);
use Test::More;

require './t/lib/common.pl';

# With POSIXLY_CORRECT set, FreeBSD's getopt_long stops at the first
# argument that isn't an option, and an unknown short option is
# "illegal" rather than "invalid". This expected output was derived
# from lib/libc/stdlib/getopt_long.c and
# contrib/elftoolchain/strings/strings.c in freebsd-src, not captured
# from a binary.

our $TODO;

my $program = 'bin/strings';
my $dir     = 't/data/strings';

sanity_test($program);

local $ENV{POSIXLY_CORRECT} = 1;

subtest 'illegal option' => sub {
	run3( [ $^X, $program, '-z', "$dir/input/mixed.bin" ], \'', \my $stdout, \my $stderr );
	my $exit = $? >> 8;

	is $exit, 1, 'exit status is 1';
	is $stdout, '', 'nothing on stdout';
	is newlines($stderr), "strings: illegal option -- z\n" . slurp("$dir/help.stderr.txt"),
		'stderr has the message and the usage text';
	};

subtest 'options after a file are files' => sub {
	run3( [ $^X, $program, "$dir/input/mixed.bin", '-t', 'x' ], \'', \my $stdout, \my $stderr );
	my $exit = $? >> 8;

	is $exit, 1, 'exit status is 1';
	is newlines($stdout), slurp("$dir/default_file.stdout.txt"), 'stdout has the strings without offsets';

	local $TODO = 'bin/strings stops at the first file it cannot open, and its message differs';
	is newlines($stderr),
		"strings: '-t': No such file or directory\nstrings: 'x': No such file or directory\n",
		'stderr has a message for each missing file';
	};

done_testing();

sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r\n/\n/g;
	return $text;
	}

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}
