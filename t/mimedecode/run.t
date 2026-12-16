use strict;
use warnings;

use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

# These cases load bin/mimedecode as a module and call run() with an
# options hash, for what the command line can't set up.

my $program = 'bin/mimedecode';
sanity_test($program);

ok require( "./$program" ), "$program loads as a module";
my $class = 'PerlPowerTools::mimedecode';

my $message = <<'EOF';
MIME-Version: 1.0
Content-Type: text/plain; name="note.txt"

a note
EOF

# Run the program on MESSAGE in DIR, and return the exit status and
# the standard error.
sub run_in {
	my( $dir ) = @_;
	open my $stdin,  '<', \$message or die "Could not open stdin: $!";
	my $error = '';
	open my $stderr, '>', \$error or die "Could not open stderr: $!";
	my $status = $class->run(
		{
		output_dir => $dir,
		program    => 'mimedecode',
		stdin      => $stdin,
		stderr     => $stderr,
		}
		);
	close $stderr;
	return( $status, defined $error ? $error : '' );
	}

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	my $data = <$fh>;
	defined $data ? $data : '';
	}

subtest 'options hash' => sub {
	my $dir = tempdir( CLEANUP => 1 );
	my( $status, $error ) = run_in( $dir );
	is $status, 0, 'exit status is 0';
	is $error, '', 'no error output';
	is slurp( catfile $dir, 'note.txt' ), "a note\n", 'saved note.txt';
	};

subtest 'dangling symbolic link' => sub {
	my $dir  = tempdir( CLEANUP => 1 );
	my $link = catfile $dir, 'note.txt';
	plan skip_all => 'no symbolic links here'
		unless eval { symlink( catfile( $dir, 'missing' ), $link ) };

	my( $status, $error ) = run_in( $dir );
	is $status, 0, 'exit status is 0';
	is $error, '', 'no error output';
	ok -l $link, 'the link is still a link';
	ok ! -e catfile( $dir, 'missing' ), 'nothing was written through the link';
	is slurp( catfile $dir, 'note-1.txt' ), "a note\n", 'saved note-1.txt instead';
	};

subtest 'output directory not writable' => sub {
	plan skip_all => 'permissions do not stop writes on Windows'
		if $^O eq 'MSWin32';
	plan skip_all => 'permissions do not stop root' if $> == 0;

	my $dir = tempdir( CLEANUP => 1 );
	chmod 0555, $dir or die "Could not chmod <$dir>: $!";
	my( $status, $error ) = run_in( $dir );
	chmod 0755, $dir;

	is $status, 1, 'exit status is 1';
	like $error, qr/\Amimedecode: \Q@{[ catfile $dir, 'note.txt' ]}\E: /,
		'error names the file it could not create';
	ok ! -e catfile( $dir, 'note.txt' ), 'no file was saved';
	};

done_testing();
