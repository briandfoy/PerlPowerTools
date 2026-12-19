use strict;
use warnings;

use Cwd qw(getcwd);
use File::Basename qw(basename);
use File::Path qw(mkpath);
use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

plan skip_all => 'bin-PL is not in the distribution; run this test from a git clone of the repo'
	unless -d 'bin-PL';

require './util/build_program.pl';

my $dir = tempdir( CLEANUP => 1 );

# The programs are in the repo, so someone has to generate them again
# after a change to a .PL file or a module.
subtest 'programs in bin are up to date' => sub {
	foreach my $source ( sort glob( 'bin-PL/*.PL' ) ) {
		my $name   = basename( $source, '.PL' );
		my $target = catfile( $dir, $name );
		my $result = run_command( $source, [ $target ], '' );
		is $result->{'stderr'}, '', "$source has no error output";
		is $result->{'exit'},   0,  "$source exit status is 0" or next;

		# git might change the line endings on Windows
		( my $in_repo = slurp( "bin/$name" ) ) =~ s/\r\n/\n/g;
		ok $in_repo eq slurp( $target ), "bin/$name matches $source"
			or diag "To update bin/$name, run: perl $source";
		}
	};

my $start_dir = getcwd();
chdir $dir or die "Could not change to <$dir>: $!";

mkpath( 'lib/PerlPowerTools/Test' );
spew( 'lib/PerlPowerTools/Test/Greet.pm', <<'EOF' );
package PerlPowerTools::Test::Greet;
use strict;
use PerlPowerTools::Test::Name;

=head1 NAME

Pod from the module

=cut

sub greet { 'Hello ' . PerlPowerTools::Test::Name::name() }

1;

__END__
text after the end of the module
EOF

spew( 'lib/PerlPowerTools/Test/Name.pm', <<'EOF' );
package PerlPowerTools::Test::Name;
sub name { 'Camelia' }
1;
EOF

my $source = <<'EOF';
#!/usr/bin/perl
use strict;
use PerlPowerTools::Test::Greet;
use PerlPowerTools::Test::Name;

print __PACKAGE__, ': ', PerlPowerTools::Test::Greet::greet(), "\n";

__END__

=head1 NAME

Pod from the program

use PerlPowerTools::Test::Greet;

=cut
EOF

subtest 'build a program' => sub {
	ok build( 'greet', $source ), 'built the program' or diag $@;
	my $built = slurp( 'greet' );

	like $built, qr/\A#!\/usr\/bin\/perl\n# Generated from bin-PL\/greet\.PL\./,
		'the generated note is after the shebang line';
	unlike $built, qr/Pod from the module/, "the module's Pod is gone";
	unlike $built, qr/text after the end/, 'the text after __END__ in the module is gone';
	like   $built, qr/Pod from the program/, "the program's Pod is still there";
	like   $built, qr/^__END__\n.*^use PerlPowerTools::Test::Greet;$/ms,
		"the program's text after __END__ did not change";

	my @packages = $built =~ m/^package (\S+);$/mg;
	is_deeply [ sort @packages ],
		[ qw(PerlPowerTools::Test::Greet PerlPowerTools::Test::Name) ],
		'each module is there once';
	};

subtest 'run the program without the modules' => sub {
	rename 'lib', 'not-lib' or die "Could not rename <lib>: $!";
	my $result = run_command( 'greet', [], '' );
	rename 'not-lib', 'lib' or die "Could not rename <not-lib>: $!";

	is $result->{'stderr'}, '', 'no error output';
	is $result->{'exit'},   0,  'exit status is 0';
	like $result->{'stdout'}, qr/\Amain: Hello Camelia\r?\n\z/, 'output is right';
	};

subtest 'line endings' => sub {
	( my $crlf = $source ) =~ s/\n/\r\n/g;
	ok build( 'crlf', $crlf ), 'built the program' or diag $@;
	( my $expected = slurp( 'greet' ) ) =~ s/greet\.PL/crlf.PL/g;
	is slurp( 'crlf' ), $expected, 'CRLF source makes the same program';
	};

subtest 'default target' => sub {
	mkdir 'bin' or die "Could not make <bin>: $!";
	open my $fh, '<', \$source or die "Could not open string: $!";
	ok eval { build_program( 'bin-PL/greet.PL', $fh ); 1 }, 'built the program' or diag $@;
	is slurp( 'bin/greet' ), slurp( 'greet' ), 'the program is in bin';
	};

subtest 'problems' => sub {
	ok ! build( 'missing', "use PerlPowerTools::Test::Missing;\n" ), 'missing module fails';
	like $@, qr/Missing\.pm/, 'error names the file';
	ok ! -e 'missing', 'did not write the program';

	ok ! build( 'import', "use PerlPowerTools::Test::Name qw(name);\n" ), 'import list fails';
	like $@, qr/\Aimport: cannot inline <use PerlPowerTools::Test::Name qw\(name\);>/,
		'error shows the line';
	ok ! -e 'import', 'did not write the program';
	};

chdir $start_dir or die "Could not change to <$start_dir>: $!";

done_testing();

sub build {
	my( $target, $text ) = @_;
	open my $fh, '<', \$text or die "Could not open string: $!";
	eval { build_program( "bin-PL/$target.PL", $fh, $target ); 1 };
	}

sub slurp {
	my( $file ) = @_;
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!";
	local $/;
	<$fh>;
	}

sub spew {
	my( $file, $text ) = @_;
	open my $fh, '>:raw', $file or die "Could not open <$file>: $!";
	print {$fh} $text;
	close $fh or die "Could not write <$file>: $!";
	}
