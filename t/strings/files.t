use strict;
use warnings;

use File::Basename qw(basename);
use Test::More;

require './t/lib/common.pl';
skip_without_test_data();

# Each case in t/data/strings is a set of files that share a NAME:
#
#   NAME.args        command-line arguments, one per line (may be empty)
#   NAME.stdin       optional standard input, as raw bytes
#   NAME.stdout.txt  expected standard output
#   NAME.stdout.re   or, instead, a pattern that standard output must
#                    match (for -v, whose version string we can't know)
#   NAME.stderr.txt  expected standard error
#   NAME.exit        expected exit status
#   NAME.todo        optional reason bin/strings doesn't match yet. Its
#                    checks are TODO tests until the file goes away.
#
# The inputs are small fixtures in t/data/strings/input, made with
# Perl's print on a :raw filehandle:
#
#   mixed.bin   strings mixed with NUL, control, DEL, CR, LF, high
#               bytes, and all ASCII punctuation
#   chars.bin   strings with tab, form feed, and vertical tab
#   wide.bin    UTF-16LE, UTF-16BE, UTF-32LE, and UTF-32BE strings, a
#               UTF-16LE string with a non-ASCII character in it, a
#               UTF-16LE string with a tab, and A-D as 0x4100-0x4400
#   second.bin  a second file, for multiple file arguments
#   long.bin    a 5000-character string, longer than any read buffer
#   eof4.bin    a NUL and then a 4-character string with no terminator
#   eof5.bin    a NUL and then a 5-character string with no terminator
#   empty.bin   no bytes
#
#   elf64le.bin  an ELF64 LSB executable with .text and .rodata
#                (SHF_ALLOC), .comment and .shstrtab (not SHF_ALLOC),
#                and .bss (SHT_NOBITS, but with bytes in the file).
#                A string runs off the end of .text into .comment,
#                and a short one off the end of .rodata into .bss.
#   elf32be.bin  the same sections in an ELF32 MSB executable
#   elf_bad_version.bin  an ELF64 header with EI_VERSION 0, which
#                libelf calls ELF but can't read, then a string
#   elf_version_2.bin  an ELF64 header with EI_VERSION 2, which libelf
#                doesn't call ELF, then a string
#   elf_core.bin  an ELF64 core file with no sections, then a string
#   elf_no_sections.bin  an ELF64 executable with no sections, then
#                a string
#
#   macho64le.bin  a 64-bit little-endian Mach-O file with a string
#                before its sections, then __TEXT,__text,
#                __TEXT,__cstring, __DATA,__data, __DATA,__text, and
#                __DATA,__bss (S_ZEROFILL, but with bytes in the file).
#                A string runs off the end of __cstring into __data.
#   macho32le.bin, macho32be.bin  the same sections in 32-bit files
#   macho_universal.bin  x86_64 and arm64 files like macho64le.bin in
#                a universal file
#   macho_universal64.bin  the same, with 64-bit offsets and sizes
#   macho_only_text.bin  only a __TEXT,__text section
#   macho_core.bin  a Mach-O core file with no sections, then a string
#   macho_truncated.bin  a Mach-O file cut off in its load commands,
#                then a string
#   java_class.bin  the start of a Java class file, which has the magic
#                number of a universal file, then a string
#
# The Mach-O fixtures were made with pack too. FreeBSD's strings
# doesn't know Mach-O, so their expected output came from macOS 15.7's
# /usr/bin/strings: with -arch all for the universal files, and with -
# for the files that are scanned whole. The offsets have FreeBSD's
# padding, and are from the start of the file in a universal file.
#
# The ELF fixtures were made with pack, and their expected output
# with a model of the scanner that is separate from bin/strings. The
# rules for which files are ELF and which sections to scan come from
# contrib/elftoolchain/libelf (elf_begin, gelf_getehdr, elf_nextscn).
#
# The reference is FreeBSD's strings, which is elftoolchain's. There
# was no FreeBSD system to run it on, so the expected output was NOT
# captured from a binary. It was derived from the source: a small Perl
# model of contrib/elftoolchain/strings/strings.c (freebsd-src main,
# last changed in commit 5eac9c1cb009615c1d9371e1ea757503a1c010e6;
# its older tag is "$Id: strings.c 3648 2018-11-22 23:26:43Z emaste $")
# and of the GNU-compatible messages and argument permuting in FreeBSD's
# lib/libc/stdlib/getopt_long.c. Without -a, strings scans only some
# sections of an ELF file, and every byte of anything else. See
# plans/strings.md for what the source didn't settle.
#
# The cases run from the repository root, so file paths in messages
# are relative to it. POSIXLY_CORRECT is removed from the environment
# because it changes how FreeBSD's getopt_long handles arguments.
#
# Line endings are compared as \n, because Windows Perl prints \r\n.

our $TODO;

delete $ENV{POSIXLY_CORRECT};

my $program = 'bin/strings';
my $dir     = 't/data/strings';

sanity_test($program);

my @cases = sort glob( "$dir/*.args" );
ok scalar @cases, "found cases in $dir";

foreach my $case ( @cases ) {
	( my $base = $case ) =~ s/\.args\z//;

	subtest basename($base) => sub {
		my %expected;
		foreach my $stream ( qw(stdout stderr) ) {
			my $file = "$base.$stream.txt";
			next if $stream eq 'stdout' and -e "$base.stdout.re";
			ok -e $file, "$file exists" or return;
			$expected{$stream} = newlines( slurp( $file ) );
			}
		my( $stdout_pattern ) = lines("$base.stdout.re");

		ok -e "$base.exit", "$base.exit exists" or return;
		my( $expected_exit ) = lines("$base.exit");

		my @args  = lines($case);
		my $stdin = -e "$base.stdin" ? slurp("$base.stdin") : '';

		my $r = run_raw( $program, \@args, $stdin );

		local $TODO = -e "$base.todo" ? join( ' ', lines("$base.todo") ) : undef;
		if( defined $stdout_pattern ) {
			like newlines( $r->{stdout} ), qr/$stdout_pattern/, 'stdout matches';
			}
		else {
			is newlines( $r->{stdout} ), $expected{stdout}, 'stdout matches';
			}
		is newlines( $r->{stderr} ), $expected{stderr}, 'stderr matches';
		is $r->{exit}, $expected_exit, "exit status is $expected_exit";
		};
	}

done_testing();

# Like run_command in t/lib/common.pl, but standard input is binary, so
# Windows does not turn its \n into \r\n and change the offsets.
sub run_raw {
	my( $program, $args, $input ) = @_;

	IPC::Run3::run3(
		[ $^X, $program, @$args ],
		\$input, \my $output, \my $error,
		{ binmode_stdin => 1 },
		);

	return {
		stdout => $output,
		stderr => $error,
		exit   => $? >> 8,
		};
	}

# The lines of FILE without their newlines, or nothing if FILE does
# not exist.
sub lines {
	my( $file ) = @_;
	return unless -e $file;
	open my $fh, '<', $file or die "Could not open <$file>: $!";
	chomp( my @lines = <$fh> );
	return @lines;
	}

# TEXT with \r\n line endings turned into \n.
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
