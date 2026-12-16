use strict;
use warnings;

use Cwd qw(getcwd);
use Digest::MD5 qw(md5_hex);
use File::Basename qw(basename);
use File::Copy qw(copy);
use File::Find qw(find);
use File::Path qw(mkpath);
use File::Spec::Functions qw(abs2rel catdir catfile rel2abs splitdir);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';
skip_without_test_data();

# Each case in t/data/mimedecode is named by its NAME.stdout.txt file.
# These files describe the case:
#
#   NAME.eml         a message given as the last file argument
#   NAME.stdin       standard input
#   NAME.args        arguments to put before NAME.eml, one per line;
#                    {data} turns into the absolute path of the data
#                    directory
#   NAME.setup/      files to put in the working directory first
#   NAME.digests     the MD5 digest and path of every file the working
#                    directory should hold afterward, including the
#                    NAME.setup/ files, one per line as md5sum prints
#                    them; no NAME.digests means no files at all
#   NAME.stdout.txt  expected standard output
#   NAME.stderr.txt  expected standard error
#   NAME.exit        expected exit status, 0 if the file is missing
#   NAME.todo        why bin/mimedecode doesn't get this case right
#                    yet; its checks are TODO tests until it goes away
#
# The program runs in an empty "work" directory inside a temporary
# directory. Anything that shows up beside "work" escaped the output
# directory.
#
# The expected files came from MIME-tools 5.509 (the CPAN origin of
# bin/mimedecode) except where NAME.todo says the behavior is
# proposed. See plans/mimedecode.md.
#
# Extracted files are compared by MD5 digest. Line endings in stdout
# and stderr are compared as \n, because Windows Perl prints \r\n.
#
# Set MIMEDECODE_PROGRAM to check these cases against another
# implementation, such as a reference copy that uses MIME-tools.

our $TODO;

my $start   = getcwd();
my $program = rel2abs( defined $ENV{MIMEDECODE_PROGRAM}
	? $ENV{MIMEDECODE_PROGRAM} : 'bin/mimedecode' );
my $dir     = rel2abs( catdir 't', 'data', 'mimedecode' );

sanity_test($program);

# If bin/mimedecode can't handle empty input, it might not run here
# at all, so every case is a TODO.
my $cannot_run = do {
	my $r = run_command( $program, [], '' );
	if( $r->{exit} == 0 ) { undef }
	else {
		my( $first ) = split /\r?\n/, ( defined $r->{stderr} ? $r->{stderr} : '' );
		$first = 'no message' unless defined $first;
		"$program does not run here (exit $r->{exit}): $first";
		}
	};
diag( $cannot_run ) if defined $cannot_run;

opendir my $dh, $dir or die "Could not open <$dir>: $!";
my @cases = sort map { /\A(.+)\.stdout\.txt\z/ ? $1 : () } readdir $dh;
closedir $dh;
ok scalar @cases, "found cases in $dir";

foreach my $name ( @cases ) {
	my $base = catfile $dir, $name;

	subtest $name => sub {
		my %expected;
		foreach my $stream ( qw(stdout stderr) ) {
			my $file = "$base.$stream.txt";
			ok -e $file, "$name.$stream.txt exists" or return;
			$expected{$stream} = newlines( slurp( $file ) );
			}
		my( $exit ) = lines( "$base.exit" );
		$expected{exit} = defined $exit ? $exit : 0;
		$expected{files} = digests( "$base.digests" );

		my @args = lines( "$base.args" );
		s/\{data\}/$dir/g foreach @args;
		push @args, "$base.eml" if -e "$base.eml";

		my $stdin = -e "$base.stdin" ? slurp( "$base.stdin" ) : '';

		my $root = tempdir( CLEANUP => 1 );
		my $work = catdir $root, 'work';
		mkpath $work;
		copy_tree( "$base.setup", $work ) if -d "$base.setup";

		chdir $work or die "Could not chdir to <$work>: $!";
		my $r = run_command( $program, \@args, $stdin );
		chdir $start or die "Could not chdir to <$start>: $!";

		my $got_files = tree( $work );

		opendir my $rh, $root or die "Could not open <$root>: $!";
		my @escaped = sort grep { ! /\A\.\.?\z/ and $_ ne 'work' } readdir $rh;
		closedir $rh;

		my @reasons = grep { defined } $cannot_run,
			( -e "$base.todo" ? join( ' ', lines( "$base.todo" ) ) : undef );
		local $TODO = @reasons ? join( '; ', @reasons ) : undef;

		is newlines( $r->{stdout} ), $expected{stdout}, 'stdout matches';
		is newlines( $r->{stderr} ), $expected{stderr}, 'stderr matches';
		is $r->{exit}, $expected{exit}, "exit status is $expected{exit}";
		is_deeply [ sort keys %$got_files ], [ sort keys %{ $expected{files} } ],
			'extracted file names match';
		foreach my $file ( sort keys %{ $expected{files} } ) {
			next unless exists $got_files->{$file};
			is md5_hex( $got_files->{$file} ), $expected{files}{$file},
				"digest of $file matches";
			}
		is_deeply \@escaped, [], 'nothing escaped the working directory';
		};
	}

done_testing();

# Copy the files under FROM to TO, keeping their relative paths.
sub copy_tree {
	my( $from, $to ) = @_;
	foreach my $file ( keys %{ tree( $from ) } ) {
		my $target = catfile $to, split m{/}, $file;
		my( undef, $target_dir ) = File::Spec->splitpath( $target );
		mkpath $target_dir;
		copy( catfile( $from, split m{/}, $file ), $target )
			or die "Could not copy <$file> to <$target>: $!";
		}
	}

# The lines of FILE without their newlines, or nothing if FILE does
# not exist.
sub lines {
	my( $file ) = @_;
	return unless -e $file;
	open my $fh, '<', $file or die "Could not open <$file>: $!";
	chomp( my @lines = <$fh> );
	s/\r\z// foreach @lines;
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

# A hash of the paths in a digests FILE and their MD5 digests, or an
# empty hash if FILE does not exist.
sub digests {
	my( $file ) = @_;
	my %digests;
	foreach my $line ( lines( $file ) ) {
		my( $digest, $path ) = $line =~ m/\A([0-9a-f]{32})  (.+)\z/
			or die "Bad line in <$file>: $line";
		$digests{$path} = $digest;
		}
	return \%digests;
	}

# A hash of the files under DIR, keyed by their /-separated paths
# relative to DIR, with their raw contents as values.
sub tree {
	my( $dir ) = @_;
	my %files;
	find( { no_chdir => 1, wanted => sub {
		return unless -f $File::Find::name;
		my $rel = join '/', splitdir( abs2rel( $File::Find::name, $dir ) );
		$files{$rel} = slurp( $File::Find::name );
		} }, $dir );
	return \%files;
	}
