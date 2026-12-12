#!/usr/bin/perl
use strict;
use warnings;

=head1 NAME

t/data/tar/generate.pl - capture the expected tar test output from BSD tar

=head1 SYNOPSIS

	# from the repository root, on macOS (or another BSD with bsdtar)
	% perl t/data/tar/generate.pl

=head1 DESCRIPTION

This makes the fixture archives in t/data/tar and the expected output
for the cases in t/data/tar/list, t/data/tar/create, and
t/data/tar/extract by running the BSD tar.

The reference is FreeBSD's tar: the libarchive bsdtar in freebsd-src
main, contrib/libarchive (libarchive 3.8.11). There's no FreeBSD
system here, so this runs /usr/bin/tar on macOS 15 (Darwin 24.6.0),
which is the same program in an older version: "bsdtar 3.5.3 -
libarchive 3.7.4 zlib/1.2.12 liblzma/5.4.3 bz2lib/1.0.8". Where the
two differ, C<freebsd_stderr> changes the captured message to what the
FreeBSD source prints, and the case gets a NAME.derived file that
says what changed and which source it came from.

It deletes the generated files in the case directories first, but
leaves the NAME.todo files, which people write.

The fixture archives use --format ustar and set their owner to
user/group (1000/100), and every item has the time in $MTIME from
t/tar/lib/harness.pl. Some fixtures are made with bsdtar options
(-P, -s, --uid, and so on) that bin/tar doesn't need to have; only the
case arguments are what bin/tar must handle.

The fixtures end in .ustar, .ustar.gz, and .pax rather than .tar or
.tar.gz because the repository's .gitignore ignores those.

When it creates archives, it gives bsdtar --no-mac-metadata,
--no-xattrs, --no-acls, and --no-fflags too, so macOS doesn't add
AppleDouble ._ files or pax headers for its extended attributes (such
as com.apple.provenance). Files on FreeBSD don't usually have those.
It checks every archive it makes for them, and dies if it finds any.

=cut

use File::Copy qw(copy);
use File::Path qw(mkpath rmtree);
use File::Spec::Functions qw(catfile catdir rel2abs);
use File::Temp qw(tempdir);

require './t/tar/lib/harness.pl';

our( $DATA_DIR, $MTIME );

my $BSDTAR = '/usr/bin/tar';
my @OWNER  = qw(--uid 1000 --gid 100 --uname user --gname group);
my @MACOS  = qw(--no-mac-metadata --no-xattrs --no-acls --no-fflags);

my $version = `$BSDTAR --version`;
die "$BSDTAR is not bsdtar: $version" unless $version =~ /\Absdtar/;
print "Using $version";

my $data_abs = rel2abs( $DATA_DIR );

sub bsdtar { run_tar( [ $BSDTAR ], @_ ) }

# The macOS messages that FreeBSD's tar (freebsd-src main,
# contrib/libarchive, libarchive 3.8.11) prints differently. Each is
# [ what, source, pattern, replacement ], and the replacement can use
# $archive, the argument to -f.
my @FREEBSD = (
	[ 'no period after the delayed-error message',
	  'tar/bsdtar.c main(): lafe_warnc(0, "Error exit delayed from previous errors")',
	  qr/^(tar: Error exit delayed from previous errors)\.$/m, sub { $1 } ],
	[ 'no blank line after the chdir error',
	  q(tar/util.c do_chdir(): lafe_errc(1, 0, "could not chdir to '%s'", ...)),
	  qr/^(tar: could not chdir to '[^\n]*')\n\n/m, sub { "$1\n" } ],
	[ 'the message for an archive that will not open',
	  q(tar/read.c read_archive(): lafe_errc(1, 0, "Error opening archive: %s", ...) and libarchive/archive_read_open_filename.c file_open(): "Failed to open '%s'"),
	  qr/^tar: [^\n]*: m: No such file or directory$/m, sub { "tar: Error opening archive: Failed to open '$_[0]'" } ],
	[ 'the message for an archive that is a directory',
	  q(libarchive/archive_read_open_filename.c file_read(): "Error reading '%s'", which replaces macOS's "Error reading fd %d"),
	  qr/^tar: Error opening archive: Error reading fd \d+$/m, sub { "tar: Error opening archive: Error reading '$_[0]'" } ],
	[ 'no period after the hard-link message',
	  q(libarchive/archive_write_disk_posix.c restore_entry(): "Hard-link target '%s' does not exist"),
	  qr/(Hard-link target '[^']*' does not exist)\./, sub { $1 } ],
	);

# Change macOS's STDERR to FreeBSD's, and return it and the notes about
# what changed
sub freebsd_stderr {
	my( $stderr, $args ) = @_;

	my $archive = '';
	foreach my $i ( 0 .. $#$args - 1 ) {
		next unless $args->[$i] =~ /\A-?[a-zA-Z]*f\z/;
		$archive = $args->[ $i + 1 ];
		last;
		}

	my @notes;
	foreach my $rule ( @FREEBSD ) {
		my( $what, $source, $pattern, $replace ) = @$rule;
		next unless $stderr =~ s/$pattern/$replace->($archive)/ge;
		push @notes, "Derived from the FreeBSD source, not captured: $what.\n",
			"  $source\n";
		}

	return( $stderr, @notes );
	}

# Die if macOS put its own metadata in an archive
sub check_no_mac_metadata {
	my( $label, $bytes ) = @_;
	return unless defined $bytes and length $bytes;
	my $plain = $bytes;
	if( substr( $bytes, 0, 2 ) eq "\x1f\x8b" ) {
		require IO::Uncompress::Gunzip;
		IO::Uncompress::Gunzip::gunzip( \$bytes => \$plain ) or die "Could not gunzip $label\n";
		}
	die "$label has macOS metadata\n"
		if $plain =~ m{(?:\A|/|\0)\._|LIBARCHIVE\.xattr|SCHILY\.xattr|com\.apple}s;
	}

sub write_file {
	my( $file, @contents ) = @_;
	open my $fh, '>:raw', $file or die "Could not write <$file>: $!\n";
	print {$fh} @contents;
	close $fh or die "Could not close <$file>: $!\n";
	}

sub clean_case_dir {
	my( $dir ) = @_;
	mkpath( $dir ) unless -d $dir;
	opendir my $dh, $dir or die "Could not open <$dir>: $!\n";
	foreach my $file ( readdir $dh ) {
		next if $file =~ /\A\./ or $file =~ /\.todo\z/;
		unlink catfile( $dir, $file );
		}
	}

sub must {
	my( $label, $r ) = @_;
	die "$label failed ($r->{exit}): $r->{stderr}" if $r->{exit};
	}

# The archives that the list and extract cases read
sub make_fixtures {
	my $root = tempdir( CLEANUP => 1 );
	my $tree = make_tree( catdir( $root, 'tree' ) );
	my $f = sub { catfile( $data_abs, @_ ) };

	# Perl's utime follows symlinks, so set the link's own time with
	# touch -h, or tar -tv would show it as a recent file. The tree is
	# for the fixtures only; the create cases leave the link's time
	# alone, and the test only checks that it isn't the target's time.
	{
	local $ENV{TZ} = 'UTC0';
	system( 'touch', '-h', '-t', '200102030405.06', catfile( $tree, 'link' ) ) == 0
		or die "Could not set the time of the symlink\n";
	}

	my @ustar = ( '--format', 'ustar', @OWNER, @MACOS );

	must basic => bsdtar( [ @ustar, '-cf', $f->('basic.ustar'), qw(hello.txt hard link dir) ], '', $tree );
	must 'basic.ustar.gz' => bsdtar( [ @ustar, '-czf', $f->('basic.ustar.gz'), '@' . $f->('basic.ustar') ], '', $tree );
	must plain => bsdtar( [ @ustar, '-cf', $f->('plain.ustar'), qw(hello.txt dir) ], '', $tree );
	must 'plain.ustar.gz' => bsdtar( [ @ustar, '-czf', $f->('plain.ustar.gz'), '@' . $f->('plain.ustar') ], '', $tree );
	must links => bsdtar( [ @ustar, '-cf', $f->('links.ustar'), qw(hello.txt hard link) ], '', $tree );
	must longname => bsdtar( [ @ustar, '-cf', $f->('longname.ustar'), 'long' ], '', $tree );
	must paxname => bsdtar( [ @OWNER, @MACOS, '-cf', $f->('paxname.pax'), 'pax' ], '', $tree );
	must absolute => bsdtar( [ @ustar, '-P', '-s', ',^,/ppt-tar-test/,', '-cf', $f->('absolute.ustar'), 'hello.txt' ], '', $tree );
	must dotdot => bsdtar( [ @ustar, '-P', '-s', ',^,../,', '-cf', $f->('dotdot.ustar'), 'hello.txt' ], '', $tree );

	# The long-listing columns grow to fit a long owner name, and stay
	# that wide for the rest of the listing
	my $short = catfile( $root, 'short.tar' );
	my $long  = catfile( $root, 'long.tar' );
	must short => bsdtar( [ @ustar, '-cf', $short, 'hello.txt' ], '', $tree );
	must long  => bsdtar( [ '--format', 'ustar', @MACOS, qw(--uid 1001 --gid 101 --uname a_long_user_name --gname a_long_group_name),
		'-cf', $long, 'dir/a.txt' ], '', $tree );
	must wide => bsdtar( [ @ustar, '-cf', $f->('wide.ustar'), "\@$short", "\@$long", "\@$short" ], '', $tree );

	write_file( $f->('not_a_tar.txt'), "This is not a tar archive.\n" x 40 );

	foreach my $fixture ( qw(basic.ustar basic.ustar.gz plain.ustar plain.ustar.gz links.ustar
			longname.ustar paxname.pax absolute.ustar dotdot.ustar wide.ustar) ) {
		check_no_mac_metadata( $fixture, slurp( $f->($fixture) ) );
		}
	}

# Write the expected stderr for a case, as FreeBSD would print it, and
# a NAME.derived file if that's not what macOS printed
sub write_stderr {
	my( $base, $stderr, $args ) = @_;
	my( $freebsd, @notes ) = freebsd_stderr( $stderr, $args );
	write_file( "$base.stderr.txt", $freebsd );
	write_file( "$base.derived", @notes ) if @notes;
	}

# [ name, args, stdin fixture ] Run from the repository root.
sub generate_list_cases {
	my $dir = catdir( $DATA_DIR, 'list' );
	clean_case_dir( $dir );

	my $d = sub { join '/', 't', 'data', 'tar', @_ };

	my @cases = (
		[ list_basic                 => [ '-tf', $d->('basic.ustar') ] ],
		[ list_verbose               => [ '-tvf', $d->('basic.ustar') ] ],
		[ list_separate_options      => [ '-t', '-v', '-f', $d->('basic.ustar') ] ],
		[ list_bundled               => [ 'tf', $d->('basic.ustar') ] ],
		[ list_bundled_verbose       => [ 'tvf', $d->('basic.ustar') ] ],
		[ list_stdin_dash            => [ '-tf', '-' ], 'basic.ustar' ],
		[ list_stdin_default         => [ '-t' ], 'basic.ustar' ],
		[ list_stdin_empty           => [ '-t' ], undef ],
		[ list_patterns              => [ '-tf', $d->('basic.ustar'), 'hello.txt', 'dir' ] ],
		[ list_pattern_subdir        => [ '-tf', $d->('basic.ustar'), 'dir/sub' ] ],
		[ list_pattern_trailing_slash=> [ '-tf', $d->('basic.ustar'), 'dir/' ] ],
		[ list_pattern_repeated      => [ '-tf', $d->('basic.ustar'), 'hello.txt', 'hello.txt' ] ],
		[ list_pattern_partial       => [ '-tf', $d->('basic.ustar'), 'hel' ] ],
		[ list_not_found             => [ '-tf', $d->('basic.ustar'), 'hello.txt', 'nothere', 'other' ] ],
		[ list_double_dash           => [ '-tf', $d->('basic.ustar'), '--', '-x' ] ],
		[ list_hardlink_verbose      => [ '-tvf', $d->('basic.ustar'), 'hard' ] ],
		[ list_symlink_verbose       => [ '-tvf', $d->('basic.ustar'), 'link' ] ],
		[ list_gzip                  => [ '-tzf', $d->('basic.ustar.gz') ] ],
		[ list_gzip_autodetect       => [ '-tf', $d->('basic.ustar.gz') ] ],
		[ list_gzip_stdin            => [ '-tz' ], 'basic.ustar.gz' ],
		[ list_gzip_flag_on_plain    => [ '-tzf', $d->('basic.ustar') ] ],
		[ list_longname              => [ '-tf', $d->('longname.ustar') ] ],
		[ list_longname_verbose      => [ '-tvf', $d->('longname.ustar') ] ],
		[ list_paxname               => [ '-tf', $d->('paxname.pax') ] ],
		[ list_paxname_verbose       => [ '-tvf', $d->('paxname.pax') ] ],
		[ list_absolute              => [ '-tvf', $d->('absolute.ustar') ] ],
		[ list_dotdot                => [ '-tf', $d->('dotdot.ustar') ] ],
		[ list_wide_verbose          => [ '-tvf', $d->('wide.ustar') ] ],
		[ error_no_mode              => [] ],
		[ error_verbose_only         => [ '-v' ] ],
		[ error_two_modes_xt         => [ '-x', '-t' ] ],
		[ error_two_modes_tc         => [ '-t', '-c' ] ],
		[ error_bad_option           => [ '-Q' ] ],
		[ error_f_no_argument        => [ '-tf' ] ],
		[ error_C_no_argument        => [ '-t', '-C' ] ],
		[ error_missing_archive      => [ '-tf', $d->('missing.tar') ] ],
		[ error_not_an_archive       => [ '-tf', $d->('not_a_tar.txt') ] ],
		[ error_archive_is_directory => [ '-tf', $d->() ] ],
		[ error_create_no_files      => [ '-cf', '-' ] ],
		);

	foreach my $case ( @cases ) {
		my( $name, $args, $stdin_file ) = @$case;
		my $base  = catfile( $dir, $name );
		my $stdin = defined $stdin_file ? slurp( catfile( $DATA_DIR, $stdin_file ) ) : '';

		my $r = bsdtar( $args, $stdin );

		write_file( "$base.args", map { "$_\n" } @$args );
		write_file( "$base.stdin", $stdin ) if defined $stdin_file;
		write_file( "$base.stdout.txt", $r->{stdout} );
		write_stderr( $base, $r->{stderr}, $args );
		write_file( "$base.exit", "$r->{exit}\n" );
		print "list/$name: exit $r->{exit}\n";
		}
	}

# [ name, args, options ] Run in %ROOT%/tree, which make_tree builds.
# The archive goes to %ROOT%/out.tar if the args mention it, and
# otherwise comes from standard output.
#
#   unordered - the entries and the stderr lines are in the order that
#               the directory gives them, so the test sorts them
#   unix      - a reason to skip this case on Windows
sub generate_create_cases {
	my $dir = catdir( $DATA_DIR, 'create' );
	clean_case_dir( $dir );

	my $out = '%ROOT%/out.tar';

	my @cases = (
		[ create_file            => [ '-cf', $out, 'hello.txt' ] ],
		[ create_order           => [ '-cf', $out, 'dir/a.txt', 'hello.txt' ] ],
		[ create_dir             => [ '-cf', $out, 'dir' ], { unordered => 1 } ],
		[ create_dir_slash       => [ '-cf', $out, 'dir/' ], { unordered => 1 } ],
		[ create_dot             => [ '-cf', $out, '-C', 'dir', '.' ], { unordered => 1 } ],
		[ create_verbose         => [ '-cvf', $out, 'hello.txt', 'dir' ], { unordered => 1 } ],
		[ create_bundled         => [ 'cf', $out, 'hello.txt' ] ],
		[ create_stdout_dash     => [ '-cf', '-', 'hello.txt' ] ],
		[ create_stdout_default  => [ '-c', 'hello.txt' ] ],
		[ create_chdir           => [ '-cf', $out, '-C', 'dir', 'a.txt', '-C', 'sub', 'b.txt' ] ],
		[ create_chdir_absolute  => [ '-cf', $out, 'hello.txt', '-C', '%ROOT%/tree/dir', 'a.txt' ] ],
		[ create_symlink         => [ '-cf', $out, 'link' ], { unix => 'needs symlinks' } ],
		[ create_hardlink        => [ '-cf', $out, 'hello.txt', 'hard' ], { unix => 'needs hard links' } ],
		[ create_longname        => [ '-cf', $out, 'long' ] ],
		[ create_paxname         => [ '-cf', $out, 'pax' ] ],
		[ create_gzip            => [ '-czf', $out, 'hello.txt' ] ],
		[ create_gzip_stdout     => [ '-cz', 'hello.txt' ] ],
		[ create_missing_file    => [ '-cf', $out, 'hello.txt', 'missing', 'dir/a.txt' ] ],
		[ create_chdir_missing   => [ '-cf', $out, '-C', '%ROOT%/nothere', 'hello.txt' ] ],
		[ create_no_files        => [ '-cf', $out ] ],
		);

	foreach my $case ( @cases ) {
		my( $name, $args, $options ) = @$case;
		$options ||= {};
		my $base = catfile( $dir, $name );

		my $root = tempdir( CLEANUP => 1 );
		my $tree = make_tree( catdir( $root, 'tree' ) );
		my %placeholders = ( ROOT => $root );

		# An old-style bundle like "cf" has to be the first argument,
		# followed by the arguments for its letters that take one
		my @args = map { expand( $_, \%placeholders ) } @$args;
		my @first;
		unless( $args[0] =~ /\A-/ ) {
			my $count = () = $args[0] =~ /[bCfT]/g;
			@first = splice @args, 0, 1 + $count;
			}
		my $r = bsdtar( [ @first, @MACOS, @args ], '', $tree );

		my $out_file = catfile( $root, 'out.tar' );
		my $source   = ( grep { /out\.tar/ } @$args ) ? 'file' : 'stdout';
		my $archive  = $source eq 'stdout' ? $r->{stdout}
			: -e $out_file ? slurp( $out_file ) : undef;

		write_file( "$base.args", map { "$_\n" } @$args );
		write_file( "$base.source", "$source\n" );
		write_file( "$base.stdout.txt", $r->{stdout} ) if $source eq 'file';
		write_stderr( $base, unexpand( $r->{stderr}, \%placeholders ), $args );
		write_file( "$base.exit", "$r->{exit}\n" );
		check_no_mac_metadata( $name, $archive );
		write_file( "$base.archive.txt", dump_archive( $archive ) ) if defined $archive and length $archive;
		write_file( "$base.unordered", "1\n" ) if $options->{unordered};
		write_file( "$base.unix", "$options->{unix}\n" ) if $options->{unix};
		print "create/$name: exit $r->{exit}\n";
		}
	}

# [ name, args, options ] Run in %ROOT%/dest. %DATA% is t/data/tar.
#
#   stdin - a fixture to put on standard input
#   setup - things to make under %ROOT% first: [ dir => PATH ] or
#           [ file => PATH, MODE, LINE ] (see make_setup)
#   unix  - a reason to skip this case on Windows
sub generate_extract_cases {
	my $dir = catdir( $DATA_DIR, 'extract' );
	clean_case_dir( $dir );

	my $plain = '%DATA%/plain.ustar';

	my @cases = (
		[ extract_basic              => [ '-xf', $plain ] ],
		[ extract_verbose            => [ '-xvf', $plain ] ],
		[ extract_bundled            => [ 'xf', $plain ] ],
		[ extract_bundled_verbose    => [ 'xvf', $plain ] ],
		[ extract_stdin_dash         => [ '-xf', '-' ], { stdin => 'plain.ustar' } ],
		[ extract_stdin_default      => [ '-x' ], { stdin => 'plain.ustar' } ],
		[ extract_chdir              => [ '-xf', $plain, '-C', '%ROOT%/other' ], { setup => [ [ dir => 'other' ] ] } ],
		[ extract_chdir_missing      => [ '-xf', $plain, '-C', '%ROOT%/nothere' ] ],
		[ extract_pattern_dir        => [ '-xf', $plain, 'dir/sub' ] ],
		[ extract_pattern_file       => [ '-xf', $plain, 'dir/a.txt' ] ],
		[ extract_not_found          => [ '-xf', $plain, 'hello.txt', 'nothere' ] ],
		[ extract_gzip               => [ '-xzf', '%DATA%/plain.ustar.gz' ] ],
		[ extract_gzip_autodetect    => [ '-xf', '%DATA%/plain.ustar.gz' ] ],
		[ extract_gzip_stdin         => [ '-xz' ], { stdin => 'plain.ustar.gz' } ],
		[ extract_longname           => [ '-xf', '%DATA%/longname.ustar' ] ],
		[ extract_paxname            => [ '-xf', '%DATA%/paxname.pax' ] ],
		[ extract_links              => [ '-xf', '%DATA%/links.ustar' ], { unix => 'needs symlinks and hard links' } ],
		[ extract_links_verbose      => [ '-xvf', '%DATA%/links.ustar' ], { unix => 'needs symlinks and hard links' } ],
		[ extract_hardlink_alone     => [ '-xf', '%DATA%/links.ustar', 'hard' ], { unix => 'needs hard links' } ],
		[ extract_absolute           => [ '-xf', '%DATA%/absolute.ustar' ],
			{ unix => 'a tar that keeps the leading / would write to C:\\ppt-tar-test' } ],
		[ extract_dotdot             => [ '-xf', '%DATA%/dotdot.ustar' ] ],
		[ extract_dotdot_verbose     => [ '-xvf', '%DATA%/dotdot.ustar' ] ],
		[ extract_overwrite          => [ '-xf', $plain, 'hello.txt' ],
			{ setup => [ [ file => 'dest/hello.txt', '0444', 'old contents' ] ] } ],
		[ extract_file_over_dir      => [ '-xf', $plain, 'hello.txt' ],
			{ setup => [ [ dir => 'dest/hello.txt' ] ] } ],
		[ extract_missing_archive    => [ '-xf', '%DATA%/missing.tar' ] ],
		);

	foreach my $case ( @cases ) {
		my( $name, $args, $options ) = @$case;
		$options ||= {};
		my $base = catfile( $dir, $name );

		my $root = tempdir( CLEANUP => 1 );
		my $dest = catdir( $root, 'dest' );
		mkpath( $dest );
		make_setup( $root, $options->{setup} );
		my %placeholders = ( ROOT => $root, DATA => $data_abs );

		my $stdin = defined $options->{stdin} ? slurp( catfile( $DATA_DIR, $options->{stdin} ) ) : '';
		my $r = bsdtar( [ map { expand( $_, \%placeholders ) } @$args ], $stdin, $dest );

		write_file( "$base.args", map { "$_\n" } @$args );
		write_file( "$base.stdin", $stdin ) if defined $options->{stdin};
		write_file( "$base.setup", setup_lines( $options->{setup} ) ) if $options->{setup};
		write_file( "$base.stdout.txt", unexpand( $r->{stdout}, \%placeholders ) );
		write_stderr( $base, unexpand( $r->{stderr}, \%placeholders ), $args );
		write_file( "$base.exit", "$r->{exit}\n" );
		write_file( "$base.tree.txt", dump_tree( $root ) );
		write_file( "$base.unix", "$options->{unix}\n" ) if $options->{unix};
		print "extract/$name: exit $r->{exit}\n";
		}
	}

# Run last, after the file-scoped variables above have their values
make_fixtures();
generate_list_cases();
generate_create_cases();
generate_extract_cases();
