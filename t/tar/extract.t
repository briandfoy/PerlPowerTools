use strict;
use warnings;

use File::Basename qw(basename);
use File::Path qw(mkpath);
use File::Spec::Functions qw(catdir catfile rel2abs);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';
skip_without_test_data();
require './t/tar/lib/harness.pl';

# Each NAME.args file in t/data/tar/extract has the arguments for one
# run of tar -x, one per line. The test makes a new temporary
# directory, %ROOT%, with an empty %ROOT%/dest in it, makes anything
# that NAME.setup lists, and runs tar in %ROOT%/dest. %DATA% is
# t/data/tar, where the fixture archives are. An optional NAME.stdin
# file is standard input.
#
# The reference is FreeBSD's tar (freebsd-src main, contrib/libarchive,
# libarchive 3.8.11). NAME.tree.txt describes everything under %ROOT%
# afterward, as dump_tree gives it, and NAME.stdout.txt,
# NAME.stderr.txt, and NAME.exit are the rest of what it did.
# t/data/tar/generate.pl captured these from /usr/bin/tar on macOS
# (bsdtar 3.5.3 - libarchive 3.7.4). Where macOS differs from FreeBSD,
# it wrote the message the FreeBSD source prints instead, and a
# NAME.derived file that says so.
#
# NAME.unix is a reason to skip the case on Windows. An optional
# NAME.todo file says why bin/tar doesn't get the case right yet, and
# turns its checks into TODO tests.

our( $DATA_DIR, $IS_WINDOWS );
our $TODO;

my $program = 'bin/tar';
my $dir     = 't/data/tar/extract';

sanity_test($program);

my @cases = sort glob( "$dir/*.args" );
ok scalar @cases, "found cases in $dir";

foreach my $args_file ( @cases ) {
	( my $base = $args_file ) =~ s/\.args\z//;

	subtest basename($base) => sub {
		if( $IS_WINDOWS and -e "$base.unix" ) {
			plan skip_all => join ' ', lines("$base.unix");
			}

		my( $exit ) = lines("$base.exit");
		my %expected = map { $_ => newlines( slurp("$base.$_.txt") ) } qw(stdout stderr);
		my @tree     = normalize_dump( lines("$base.tree.txt") );

		my $root = tempdir( CLEANUP => 1 );
		my $dest = catdir( $root, 'dest' );
		mkpath( $dest );
		make_setup( $root, read_setup("$base.setup") ) if -e "$base.setup";

		my %placeholders = ( ROOT => $root, DATA => rel2abs($DATA_DIR) );
		my @args  = map { expand( $_, \%placeholders ) } lines($args_file);
		my $stdin = -e "$base.stdin" ? slurp("$base.stdin") : '';

		my $r = run_tar( perl_tar(), \@args, $stdin, $dest );

		local $TODO = -e "$base.todo" ? join( ' ', lines("$base.todo") ) : undef;

		is $r->{exit}, $exit, "exit status is $exit";
		is unexpand( newlines( $r->{stdout} ), \%placeholders ), $expected{stdout}, 'stdout matches';
		is unexpand( newlines( $r->{stderr} ), \%placeholders ), $expected{stderr}, 'stderr matches';

		my @got = dump_tree( $root );
		chomp @got;
		is_deeply [ normalize_dump( @got ) ], \@tree, 'extracted files match'
			or diag( join "\n", 'got:', @got );

		# a read-only file or directory would stop the cleanup
		chmod 0755, $dest;
		};
	}

done_testing();
