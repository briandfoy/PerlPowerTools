use strict;
use warnings;

=head1 NAME

t/tar/lib/harness.pl - shared code for the tar tests and t/data/tar/generate.pl

=head1 DESCRIPTION

The tar tests compare bin/tar against FreeBSD's tar (freebsd-src
main, contrib/libarchive, libarchive 3.8.11). F<t/data/tar/generate.pl>
captured the expected output from the same program on macOS
(/usr/bin/tar, bsdtar 3.5.3 - libarchive 3.7.4) and changed the few
messages where FreeBSD's source differs. Both sides use this file, so
they build the same input tree and describe archives and extracted
trees the same way.

Archives hold owners and times that differ from system to system, so
the tests never compare archive bytes. Instead, C<dump_archive> turns
the ustar headers into lines of text without the owner fields, and
C<dump_tree> does the same for an extracted tree.

=cut

use Cwd qw(getcwd);
use File::Find ();
use File::Path qw(mkpath);
use File::Spec::Functions qw(catfile catdir rel2abs);
use IPC::Run3 qw(run3);

# Every file and directory in the trees and fixture archives has this
# modification time: 2001-02-03 04:05:06 UTC. That's more than six
# months ago, so tar -tv shows the year instead of the time of day.
our $MTIME = 981173106;

our $IS_WINDOWS = $^O eq 'MSWin32';

our $DATA_DIR = catdir( qw(t data tar) );

# Extracted modes depend on the umask, and bsdtar applies it when it
# doesn't have -p.
umask 022;

# The names in the long-name part of the tree. The path of the file
# is longer than 100 characters, so it needs ustar's prefix field, and
# PAX_NAME is a single name longer than 100 characters, which ustar
# can't store at all.
our $LONG_DIR  = join '/', 'long', 'a' x 50, 'b' x 50;
our $LONG_FILE = "$LONG_DIR/" . ( 'c' x 40 ) . '.txt';
our $PAX_NAME  = 'pax/' . ( 'p' x 120 ) . '.txt';

# The input tree for the create tests and the fixture archives:
# [ path, kind, mode or target, contents ]
our @TREE = (
	[ 'hello.txt',     'file',     0644, "Hello, world!\n"         ],
	[ 'hard',          'hardlink', 'hello.txt'                     ],
	[ 'link',          'symlink',  'hello.txt'                     ],
	[ 'dir',           'dir',      0755                            ],
	[ 'dir/a.txt',     'file',     0644, "line one\nline two\n"    ],
	[ 'dir/empty.txt', 'file',     0644, ''                        ],
	[ 'dir/sub',       'dir',      0755                            ],
	[ 'dir/sub/b.txt', 'file',     0755, "deep\n"                  ],
	[ 'long',          'dir',      0755                            ],
	[ 'long/' . 'a' x 50, 'dir',   0755                            ],
	[ $LONG_DIR,       'dir',      0755                            ],
	[ $LONG_FILE,      'file',     0644, "long name\n"             ],
	[ 'pax',           'dir',      0755                            ],
	[ $PAX_NAME,       'file',     0644, "pax name\n"              ],
	);

=head2 Functions

=over 4

=item * can_symlink, can_hardlink

True if this system can make that kind of link.

=cut

sub can_symlink  { return 0 if $IS_WINDOWS; eval { symlink( '', '' ); 1 } }
sub can_hardlink { ! $IS_WINDOWS }

=item * make_tree( DIR )

Make the files in @TREE under DIR, leaving out the links that this
system can't make. Every item gets $MTIME, and the directories get
theirs last so making their contents doesn't change it.

=cut

sub make_tree {
	my( $root ) = @_;
	mkpath( $root ) unless -d $root;

	my @dirs;
	foreach my $item ( @TREE ) {
		my( $path, $kind, $extra, $contents ) = @$item;
		my $full = catfile( $root, split m{/}, $path );

		if( $kind eq 'dir' ) {
			mkpath( $full ) unless -d $full;
			chmod $extra, $full;
			push @dirs, $full;
			}
		elsif( $kind eq 'file' ) {
			open my $fh, '>:raw', $full or die "Could not create <$full>: $!\n";
			print {$fh} $contents;
			close $fh;
			chmod $extra, $full;
			utime $MTIME, $MTIME, $full;
			}
		elsif( $kind eq 'hardlink' ) {
			next unless can_hardlink();
			link catfile( $root, split m{/}, $extra ), $full
				or die "Could not link <$full>: $!\n";
			}
		elsif( $kind eq 'symlink' ) {
			next unless can_symlink();
			symlink $extra, $full or die "Could not symlink <$full>: $!\n";
			}
		}

	utime $MTIME, $MTIME, $_ foreach reverse @dirs;

	return $root;
	}

=item * make_setup( ROOT, SETUP )

Make what an extract case needs to exist before it runs. SETUP is an
array of [ dir => PATH ] and [ file => PATH, OCTAL_MODE, LINE ], where
the file's contents are LINE and a newline. Paths are under ROOT.

=item * setup_lines( SETUP )

SETUP as the lines of a NAME.setup file, with tabs between the fields.

=item * read_setup( FILE )

The SETUP in a NAME.setup file.

=cut

sub make_setup {
	my( $root, $setup ) = @_;
	foreach my $item ( @{ $setup || [] } ) {
		my( $kind, $path, $mode, $line ) = @$item;
		my $full = catfile( $root, split m{/}, $path );
		if( $kind eq 'dir' ) {
			mkpath( $full );
			}
		elsif( $kind eq 'file' ) {
			open my $fh, '>:raw', $full or die "Could not create <$full>: $!\n";
			print {$fh} "$line\n";
			close $fh;
			chmod oct $mode, $full;
			}
		else {
			die "Unknown setup kind <$kind>\n";
			}
		}
	}

sub setup_lines { map { join( "\t", @$_ ) . "\n" } @{ $_[0] } }

sub read_setup { [ map { [ split /\t/ ] } lines( $_[0] ) ] }

=item * run_tar( COMMAND, ARGS, STDIN, CWD )

Run COMMAND (an array reference) with ARGS, the bytes of STDIN on
standard input, and in directory CWD if given. Returns a hash with
the raw bytes of stdout and stderr and the exit status.

The environment has TZ=UTC0 and LC_ALL=C, so dates and messages don't
depend on where the test runs, and nothing that tar would read as a
default archive (TAPE) or extra options.

=cut

sub run_tar {
	my( $command, $args, $stdin, $cwd ) = @_;
	$stdin = '' unless defined $stdin;

	local %ENV = %ENV;
	delete @ENV{ qw(TAPE TAR_READER_OPTIONS TAR_WRITER_OPTIONS LANG LANGUAGE) };
	$ENV{TZ}     = 'UTC0';
	$ENV{LC_ALL} = 'C';

	my $old_dir = getcwd();
	if( defined $cwd ) { chdir $cwd or die "Could not chdir to <$cwd>: $!\n" }

	my( $stdout, $stderr ) = ( '', '' );
	run3 [ @$command, @$args ], \$stdin, \$stdout, \$stderr,
		{ binmode_stdin => 1, binmode_stdout => 1, binmode_stderr => 1 };
	my $exit = $? >> 8;

	chdir $old_dir or die "Could not chdir back to <$old_dir>: $!\n";

	return { stdout => $stdout, stderr => $stderr, exit => $exit };
	}

=item * perl_tar()

The command to run bin/tar, as an absolute path so that it works from
any directory.

=cut

sub perl_tar { [ $^X, rel2abs( catfile( qw(bin tar) ) ) ] }

=item * dump_archive( BYTES )

Describe the archive in BYTES, which may be gzipped, as lines of text:
first a line for the archive as a whole, then one for each header.
The lines leave out the owner fields, uid, gid, uname, and gname, and
say whether the checksum is right instead of what it is.

=cut

sub dump_archive {
	my( $bytes ) = @_;

	my $compression = 'none';
	if( substr( $bytes, 0, 2 ) eq "\x1f\x8b" ) {
		$compression = 'gzip';
		require IO::Uncompress::Gunzip;
		my $plain;
		# bsdtar pads gzipped output to stdout with zeros to a whole
		# 10240-byte block, so stop at the end of the gzip stream.
		IO::Uncompress::Gunzip::gunzip( \$bytes => \$plain, MultiStream => 0, Transparent => 0 )
			or die "Could not gunzip: $IO::Uncompress::Gunzip::GunzipError\n";
		$bytes = $plain;
		}

	my @lines;
	my $offset = 0;
	my $zero_blocks = 0;
	while( $offset + 512 <= length $bytes ) {
		my $block = substr $bytes, $offset, 512;
		$offset += 512;

		if( $block eq "\0" x 512 ) { $zero_blocks++; next }
		push @lines, "error=data after end of archive" if $zero_blocks;
		$zero_blocks = 0;

		my %h;
		@h{ qw(name mode uid gid size mtime chksum typeflag linkname
			magic version uname gname devmajor devminor prefix) }
			= unpack 'a100 a8 a8 a8 a12 a12 a8 a1 a100 a6 a2 a32 a32 a8 a8 a155', $block;

		foreach my $key ( qw(name linkname magic uname gname prefix) ) {
			$h{$key} =~ s/\0.*//s;
			}
		foreach my $key ( qw(mode size mtime chksum) ) {
			( my $digits = $h{$key} ) =~ s/[\0 ]+\z//;
			$digits =~ s/\A\s+//;
			$h{$key} = $digits =~ m/\A[0-7]+\z/ ? oct $digits : "bad($digits)";
			}

		my $sum = unpack '%32C*', substr( $block, 0, 148 ) . ( ' ' x 8 ) . substr( $block, 156 );
		my $size = $h{size} =~ m/\A\d+\z/ ? $h{size} : 0;
		my $data = substr $bytes, $offset, $size;
		$offset += 512 * int( ( $size + 511 ) / 512 );

		push @lines, join ' ',
			'name='     . escape( $h{name} ),
			'prefix='   . escape( $h{prefix} ),
			'type='     . escape( $h{typeflag} ),
			'mode='     . ( $h{mode} =~ m/\A\d+\z/ ? sprintf( '%04o', $h{mode} & 07777 ) : $h{mode} ),
			'size='     . $h{size},
			'mtime='    . ( $h{mtime} eq $MTIME ? 'fixture' : 'other' ),
			'linkname=' . escape( $h{linkname} ),
			'magic='    . escape( $h{magic} ),
			'version='  . escape( $h{version} ),
			'checksum=' . ( $sum == $h{chksum} ? 'ok' : 'bad' ),
			'data='     . escape( $data );
		}

	unshift @lines, join ' ',
		"compression=$compression",
		'length=' . length( $bytes ),
		"trailing_zero_blocks=$zero_blocks",
		'leftover_bytes=' . ( length( $bytes ) - $offset );

	return map { "$_\n" } @lines;
	}

=item * dump_tree( ROOT )

Describe the files under ROOT as sorted lines of text. A time is
"fixture" if it's $MTIME, the time of everything in the fixture
archives, and "other" if it isn't, such as for a directory that the
test or tar made.

=cut

sub dump_tree {
	my( $root ) = @_;

	my @lines;
	File::Find::find( {
		no_chdir => 1,
		wanted   => sub {
			my $path = $File::Find::name;
			( my $rel = substr $path, length $root ) =~ s{\A[\\/]+}{};
			return unless length $rel;
			$rel =~ tr{\\}{/};

			my @stat  = lstat $path;
			my $mode  = sprintf 'mode=%04o', $stat[2] & 07777;
			my $mtime = 'mtime=' . ( $stat[9] == $MTIME ? 'fixture' : 'other' );

			if( -l _ ) {
				push @lines, "$rel symlink target=" . escape( readlink $path );
				}
			elsif( -d _ ) {
				push @lines, "$rel/ dir $mode $mtime";
				}
			elsif( -f _ ) {
				open my $fh, '<:raw', $path or die "Could not read <$path>: $!\n";
				my $data = do { local $/; <$fh> };
				$data = '' unless defined $data;
				push @lines, "$rel file $mode $mtime links=$stat[3] data=" . escape( $data );
				}
			else {
				push @lines, "$rel other";
				}
			},
		}, $root );

	return map { "$_\n" } sort @lines;
	}

=item * normalize_dump( LINES )

Remove what this platform can't reproduce from dump lines: on Windows,
modes, link counts, and directory times.

=cut

sub normalize_dump {
	my @lines = @_;
	return @lines unless $IS_WINDOWS;
	foreach ( @lines ) {
		s/ mode=\S+//;
		s/ links=\S+//;
		s/ mtime=\S+// if m{\A\S+/ dir};
		}
	return @lines;
	}

=item * escape( STRING )

STRING with backslashes, spaces, and anything not printable ASCII as
\xHH escapes, so a dump field is one word.

=cut

sub escape {
	my( $string ) = @_;
	$string = '' unless defined $string;
	$string =~ s/([^\x21-\x5b\x5d-\x7e])/sprintf '\\x%02x', ord $1/ge;
	return $string;
	}

=item * expand( STRING, PLACEHOLDERS )

Replace %NAME% in STRING with the values in the PLACEHOLDERS hash.

=item * unexpand( STRING, PLACEHOLDERS )

The reverse: replace the values with their %NAME%, longest first, so
that output that mentions a temporary path can match the expected
output.

=cut

sub expand {
	my( $string, $placeholders ) = @_;
	$string =~ s/%([A-Z]+)%/exists $placeholders->{$1} ? $placeholders->{$1} : "%$1%"/ge;
	return $string;
	}

sub unexpand {
	my( $string, $placeholders ) = @_;
	foreach my $name ( sort { length $placeholders->{$b} <=> length $placeholders->{$a} } keys %$placeholders ) {
		my $value = $placeholders->{$name};
		$string =~ s/\Q$value\E/%$name%/g;
		}
	return $string;
	}

=item * lines( FILE )

The lines of FILE without their newlines, or nothing if FILE does not
exist.

=item * slurp( FILE )

The raw bytes of FILE.

=item * newlines( TEXT )

TEXT with \r\n line endings turned into \n.

=back

=cut

sub lines {
	my( $file ) = @_;
	return unless -e $file;
	open my $fh, '<', $file or die "Could not open <$file>: $!\n";
	chomp( my @lines = <$fh> );
	s/\r\z// foreach @lines;
	return @lines;
	}

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!\n";
	local $/;
	my $data = <$fh>;
	return defined $data ? $data : '';
	}

sub newlines {
	my( $text ) = @_;
	$text = '' unless defined $text;
	$text =~ s/\r\n/\n/g;
	return $text;
	}

1;
