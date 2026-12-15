use strict;
use warnings;

use File::Basename qw(basename);
use File::Spec::Functions qw(catdir catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';
skip_without_test_data();
require './t/tar/lib/harness.pl';

# Each NAME.args file in t/data/tar/create has the arguments for one
# run of tar -c, one per line. The test builds the tree from
# t/tar/lib/harness.pl in %ROOT%/tree, a new temporary directory, and
# runs tar there. The archive goes to %ROOT%/out.tar when NAME.source
# says "file", and to standard output when it says "stdout".
#
# The reference is FreeBSD's tar (freebsd-src main, contrib/libarchive,
# libarchive 3.8.11). NAME.archive.txt describes the archive it makes,
# as dump_archive gives it: the ustar headers without the owner
# fields, and the contents. If it doesn't exist, tar made no archive.
# NAME.stderr.txt, NAME.exit, and for archives in files,
# NAME.stdout.txt, are the rest of what it did. t/data/tar/generate.pl
# captured all of these from /usr/bin/tar on macOS (bsdtar 3.5.3 -
# libarchive 3.7.4, with its AppleDouble and xattr output turned off).
# Where macOS differs from FreeBSD, it wrote the message the FreeBSD
# source prints instead, and a NAME.derived file that says so.
#
# NAME.unordered means the entries and messages come in the order
# that the directory lists them, which can be different here, so the
# test sorts them. NAME.unix is a reason to skip the case on Windows.
# An optional NAME.todo file says why bin/tar doesn't get the case
# right yet, and turns its checks into TODO tests.

our( $DATA_DIR, $IS_WINDOWS );
our $TODO;

my $program = 'bin/tar';
my $dir     = 't/data/tar/create';

sanity_test($program);

my $can_gunzip = eval { require IO::Uncompress::Gunzip; 1 };

my @cases = sort glob( "$dir/*.args" );
ok scalar @cases, "found cases in $dir";

foreach my $args_file ( @cases ) {
	( my $base = $args_file ) =~ s/\.args\z//;

	subtest basename($base) => sub {
		if( $IS_WINDOWS and -e "$base.unix" ) {
			plan skip_all => join ' ', lines("$base.unix");
			}

		my( $source )    = lines("$base.source");
		my( $exit )      = lines("$base.exit");
		my $unordered    = -e "$base.unordered";
		my $stderr       = newlines( slurp("$base.stderr.txt") );
		my @archive_dump = lines("$base.archive.txt");

		my $root = tempdir( CLEANUP => 1 );
		my $tree = make_tree( catdir( $root, 'tree' ) );

		# A symlink's own mode depends on the system: macOS, where the
		# expected output came from, makes it 0755, and Linux 0777. tar
		# archives whatever lstat says, so expect that.
		if( my @link_stat = lstat catfile( $tree, 'link' ) ) {
			my $link_mode = sprintf '%04o', $link_stat[2] & 07777;
			s/( type=2 mode=)\d+/$1$link_mode/ foreach @archive_dump;
			}

		my %placeholders = ( ROOT => $root );
		my @args = map { expand( $_, \%placeholders ) } lines($args_file);

		my $r = run_tar( perl_tar(), \@args, '', $tree );

		local $TODO = -e "$base.todo" ? join( ' ', lines("$base.todo") ) : undef;

		is $r->{exit}, $exit, "exit status is $exit";

		my $got_stderr = unexpand( newlines( $r->{stderr} ), \%placeholders );
		if( $unordered ) { is_deeply [ sort split /^/, $got_stderr ], [ sort split /^/, $stderr ], 'stderr matches (sorted)' }
		else             { is $got_stderr, $stderr, 'stderr matches' }

		my $out_file = catfile( $root, 'out.tar' );
		my $archive;
		if( $source eq 'file' ) {
			is newlines( $r->{stdout} ), newlines( slurp("$base.stdout.txt") ), 'stdout matches';
			$archive = slurp( $out_file ) if -e $out_file;
			}
		else {
			$archive = $r->{stdout};
			}

		unless( @archive_dump ) {
			ok( ( ! defined $archive or ! length $archive ), 'made no archive' );
			return;
			}

		ok( ( defined $archive and length $archive ), 'made an archive' ) or return;

		SKIP: {
			skip 'IO::Uncompress::Gunzip is not available', 1
				if substr( $archive, 0, 2 ) eq "\x1f\x8b" and ! $can_gunzip;

			my @got = eval { dump_archive( $archive ) };
			chomp @got;
			@got = normalize_dump( @got );
			my @expected = normalize_dump( @archive_dump );

			if( $unordered ) {
				my( $got_head, @got_rest ) = @got;
				my( $exp_head, @exp_rest ) = @expected;
				@got      = ( $got_head, sort @got_rest );
				@expected = ( $exp_head, sort @exp_rest );
				}

			is_deeply \@got, \@expected, 'archive headers and contents match'
				or diag( join "\n", 'got:', @got );
			}
		};
	}

# bsdtar takes the leading / off of a member name, says so once, and
# still succeeds. The name has the temporary directory in it, so this
# one can't be a data file. This is what /usr/bin/tar on macOS did,
# and FreeBSD's tar/util.c has the same message, printed once
# (warn_strip_leading_char):
#
#	% tar -cf out.tar /private/tmp/.../tree/hello.txt /private/tmp/.../tree/hello.txt
#	tar: Removing leading '/' from member names
subtest 'absolute path' => sub {
	plan skip_all => 'absolute paths start with a drive letter on Windows' if $IS_WINDOWS;

	my $root = tempdir( CLEANUP => 1 );
	my $tree = make_tree( catdir( $root, 'tree' ) );
	my $out  = catfile( $root, 'out.tar' );
	my $hello = catfile( $tree, 'hello.txt' );
	( my $member = $hello ) =~ s{\A/+}{};

	my $r = run_tar( perl_tar(), [ '-cf', $out, $hello, $hello ], '', $root );

	is $r->{exit}, 0, 'exit status is 0';
	is newlines( $r->{stderr} ), "tar: Removing leading '/' from member names\n",
		'stderr says it removed the leading / once';

	my @dump = -e $out ? dump_archive( slurp($out) ) : ();
	shift @dump;
	my @names = map { m/\Aname=(\S*) prefix=(\S*)/ ? ( length $2 ? "$2/$1" : $1 ) : () } @dump;
	is_deeply \@names, [ ( escape($member) ) x 2 ], 'both members have the path without the leading /';
	};

done_testing();
