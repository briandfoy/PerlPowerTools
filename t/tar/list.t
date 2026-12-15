use strict;
use warnings;

use File::Basename qw(basename);
use File::Spec::Functions qw(catfile);
use Test::More;

require './t/lib/common.pl';
skip_without_test_data();
require './t/tar/lib/harness.pl';

# Each NAME.args file in t/data/tar/list has the arguments for one run
# of tar, one per line, from the repository root. These are the cases
# that don't write anything: listing (-t) and the errors that stop tar
# before it starts. An optional NAME.stdin file is standard input.
#
# NAME.stdout.txt, NAME.stderr.txt, and NAME.exit are what FreeBSD's
# tar (freebsd-src main, contrib/libarchive, libarchive 3.8.11) does.
# t/data/tar/generate.pl captured them from /usr/bin/tar on macOS
# (bsdtar 3.5.3 - libarchive 3.7.4) with TZ=UTC0 and LC_ALL=C. Where
# that differs from FreeBSD, it wrote the message the FreeBSD source
# prints instead, and a NAME.derived file that says so.
#
# An optional NAME.todo file says why bin/tar doesn't get that case
# right yet. Its checks are TODO tests until the file goes away.
#
# Line endings are compared as \n, because Windows Perl prints \r\n.

our( $DATA_DIR );
our $TODO;

my $program = 'bin/tar';
my $dir     = 't/data/tar/list';

sanity_test($program);

my @cases = sort glob( "$dir/*.args" );
ok scalar @cases, "found cases in $dir";

foreach my $args_file ( @cases ) {
	( my $base = $args_file ) =~ s/\.args\z//;

	subtest basename($base) => sub {
		my %expected;
		foreach my $stream ( qw(stdout stderr) ) {
			my $file = "$base.$stream.txt";
			ok -e $file, "$file exists" or return;
			$expected{$stream} = newlines( slurp($file) );
			}
		( $expected{exit} ) = lines("$base.exit");

		my @args  = lines($args_file);
		my $stdin = -e "$base.stdin" ? slurp("$base.stdin") : '';

		my $r = run_tar( perl_tar(), \@args, $stdin );

		local $TODO = -e "$base.todo" ? join( ' ', lines("$base.todo") ) : undef;
		is newlines( $r->{stdout} ), $expected{stdout}, 'stdout matches';
		is newlines( $r->{stderr} ), $expected{stderr}, 'stderr matches';
		is $r->{exit}, $expected{exit}, "exit status is $expected{exit}";
		};
	}

done_testing();
