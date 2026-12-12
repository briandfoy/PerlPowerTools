use strict;
use warnings;

use File::Copy qw(copy);
use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

# Files too big to keep in the repo, made here instead. The reference
# is FreeBSD's usr.bin/cksum at revision
# e9ac41698b2f322d55ccf9da50a3596edb2c1800. The expected output was
# captured from the macOS 15.7 /usr/bin/sum and /usr/bin/cksum (one
# binary, file_cmds-457.140.3), and every value matches a computation
# from FreeBSD's sum1.c, sum2.c, crc.c, and crc32.c.
#
# large.bin is 1 MiB + 1 bytes, so its block counts round up: 1025
# blocks of 1024 bytes for sum and -o 1, and 2049 blocks of 512 bytes
# for -o 2.
#
# wrap.bin is 16843010 bytes of 0xff. Their sum, 4294967550, does not
# fit in 32 bits, and -o 2 keeps only the low 32 bits, as BSD's
# uint32_t does, so it gets 254 instead of 255. Only -o 2 reads it,
# because the other algorithms take too long on it in Perl.

my $program = 'bin/sum';
sanity_test($program);

my $tempdir = tempdir( CLEANUP => 1 );
my $cksum   = cksum_program($tempdir);

my $large = catfile( $tempdir, 'large.bin' );
my $x = 1;
write_file( $large,
	join '', map { $x = ( $x * 75 + 74 ) % 65537; chr( $x & 0xff ) } 1 .. 1048577 );

my $wrap = catfile( $tempdir, 'wrap.bin' );
write_file( $wrap, "\xff" x 16843010 );

our $TODO;

# label, program, options, file, expected output before the file name,
# and why bin/sum doesn't get it right yet
my @cases = (
	[ 'sum',              $program, [],           $large, '61623 1025'         ],
	[ 'cksum',            $cksum,   [],           $large, '1187722136 1048577' ],
	[ 'cksum -o 1',       $cksum,   [ qw(-o 1) ], $large, '61623 1025'         ],
	[ 'cksum -o 2',       $cksum,   [ qw(-o 2) ], $large, '2189 2049'          ],
	[ 'cksum -o 3',       $cksum,   [ qw(-o 3) ], $large, '1739718901 1048577',
		'bin/sum has no -o 3 (the zlib-style CRC-32)' ],
	[ 'cksum -o 2 wraps', $cksum,   [ qw(-o 2) ], $wrap,  '254 32897'          ],
	);

foreach my $case ( @cases ) {
	my( $label, $command, $args, $file, $expected, $todo ) = @$case;
	subtest $label => sub {
		local $TODO = $todo;
		my $r = run_command( $command, [ @$args, $file ], '' );
		( my $stdout = defined $r->{stdout} ? $r->{stdout} : '' ) =~ s/\r\n/\n/g;
		is $stdout,     "$expected $file\n", 'stdout matches';
		is $r->{stderr}, '',                 'no stderr';
		is $r->{exit},   0,                  'exit status is 0';
		};
	}

done_testing();

# bin/cksum if there is one, otherwise a copy of bin/sum named cksum,
# since bin/sum acts like cksum when its name has cksum in it.
sub cksum_program {
	my( $dir ) = @_;
	return 'bin/cksum' if -e 'bin/cksum';
	my $copy = catfile( $dir, 'cksum' );
	copy( 'bin/sum', $copy ) or die "Could not copy bin/sum to <$copy>: $!";
	return $copy;
	}

sub write_file {
	my( $file, $data ) = @_;
	open my $fh, '>:raw', $file or die "Could not open <$file>: $!";
	print {$fh} $data;
	close $fh or die "Could not close <$file>: $!";
	}
