use strict;
use warnings;

use Cwd qw(getcwd);
use File::Basename qw(basename);
use File::Path qw(mkpath);
use File::Spec::Functions qw(catdir catfile rel2abs);
use File::Temp qw(tempdir);
use Test::More;

require './t/lib/common.pl';

plan skip_all => 'bin-PL is not in the distribution; run this test from a git clone of the repo'
	unless -d 'bin-PL';

my $script = rel2abs( catfile( 'util', 'insert_modules.pl' ) );
my $class  = 'PerlPowerTools::insert_modules';

subtest 'load the modulino' => sub {
	require_ok( $script );
	can_ok( $class, qw(run insert_modules last_commit slurp spew) );
	};

# The programs are in the repo, so someone has to generate them again
# after a change to a file in bin-PL or a module.
subtest 'programs in bin are up to date' => sub {
	foreach my $source ( glob( catfile( 'bin-PL', '*.PL' ) ) ) {
		my $name = basename( $source, '.PL' );
		my $expected = hide_date( $class->insert_modules( $class->slurp( $source ) ) );
		ok hide_date( $class->slurp( catfile( 'bin', $name ) ) ) eq $expected, "bin/$name matches $source"
			or diag "To update bin/$name, run: perl util/insert_modules.pl";
		}
	};

subtest 'last commit' => sub {
	my $module = catfile( 'lib', 'PerlPowerTools', 'SymbolicMode.pm' );
	my $sha = $class->last_commit( $module );
	plan skip_all => 'git does not know the last commit' unless defined $sha;

	like $sha, qr/\A[0-9a-f]+\z/, 'the SHA is only hex digits';
	like $class->insert_modules( "use PerlPowerTools::SymbolicMode;\n" ),
		qr/^# Inserted from \S+ \(commit $sha\) on \d{4}-\d\d-\d\d$/m, 'the comment has the SHA and the date';
	is $class->last_commit( catfile( 'lib', 'not-there.pm' ) ), undef, 'no SHA for a file that is not in git';
	};

# work somewhere else so the rest does not change the programs in the repo
my $dir = tempdir( CLEANUP => 1 );
my $start_dir = getcwd();
chdir $dir or die "Could not change to <$dir>: $!";
mkpath( [ 'bin', 'bin-PL', catdir( 'lib', 'PerlPowerTools' ) ] );

spew( catfile( 'lib', 'PerlPowerTools', 'Greet.pm' ), <<'EOT' );
BEGIN {
## generator
package PerlPowerTools::Greet;
use strict;

sub greet { "Hello $_[0]" }
}

## do not insert into programs

1;
EOT

spew( catfile( 'lib', 'PerlPowerTools', 'Name.pm' ), <<'EOT' );
BEGIN {
package PerlPowerTools::Name;

sub name { 'Camelia' }
}

## do not insert into programs

1;
EOT

my $source = <<"EOT";
#!/usr/bin/perl
use strict;
use PerlPowerTools::Greet;
use PerlPowerTools::Name;

# \x{263A}
print __PACKAGE__, ': ', PerlPowerTools::Greet::greet( PerlPowerTools::Name::name() ), "\\n";
EOT

my $expected = <<"EOT";
#!/usr/bin/perl
use strict;
BEGIN {
# Inserted from lib/PerlPowerTools/Greet.pm on YYYY-MM-DD
package PerlPowerTools::Greet;
use strict;

sub greet { "Hello \$_[0]" }
}


BEGIN {
package PerlPowerTools::Name;

sub name { 'Camelia' }
}



# \x{263A}
print __PACKAGE__, ': ', PerlPowerTools::Greet::greet( PerlPowerTools::Name::name() ), "\\n";
EOT

my $greet = catfile( 'bin', 'greet' );

subtest 'insert the modules' => sub {
	ok hide_date( $class->insert_modules( $source ) ) eq $expected, 'the text of each module replaces its use line';
	is $class->insert_modules( "print 1;\n" ), "print 1;\n", 'text without modules does not change';
	};

subtest 'create the programs' => sub {
	spew( catfile( 'bin-PL', 'greet.PL' ), $source );

	my $result = run_command( $script, [], '' );
	is $result->{'stderr'}, '', 'no error output';
	is $result->{'exit'},   0,  'exit status is 0';
	ok hide_date( $class->slurp( $greet ) ) eq $expected, 'the program has the modules';
	};

subtest 'run the program without the modules' => sub {
	rename 'lib', 'not-lib' or die "Could not rename <lib>: $!";
	my $result = run_command( $greet, [], '' );
	rename 'not-lib', 'lib' or die "Could not rename <not-lib>: $!";

	is $result->{'stderr'}, '', 'no error output';
	is $result->{'exit'},   0,  'exit status is 0';
	like $result->{'stdout'}, qr/\Amain: Hello Camelia\r?\n\z/, 'output is right';
	};

subtest 'problems' => sub {
	my $directory = catfile( 'bin', 'directory' );
	my $missing   = catfile( 'lib', 'PerlPowerTools', 'Missing.pm' );

	mkpath( $directory );
	spew( catfile( 'bin-PL', 'directory.PL' ), $source );
	spew( catfile( 'bin-PL', 'missing.PL' ),   "use PerlPowerTools::Missing;\n" );
	unlink $greet;

	my $result = run_command( $script, [], '' );
	like $result->{'stderr'}, qr/^Could not open <\Q$directory\E>/m, 'warns about a program it cannot write';
	like $result->{'stderr'}, qr/^Did not find \Q$missing\E$/m, 'warns about a missing module';
	ok -e $greet, 'still creates the other programs';
	};

chdir $start_dir or die "Could not change to <$start_dir>: $!";

done_testing();

# The date changes each time someone creates the programs. The SHA
# changes when someone commits the module, and it's wrong or missing if
# git does not have all of the history.
sub hide_date {
	my( $text ) = @_;
	$text =~ s/^(# Inserted from \S+)(?: \(commit [0-9a-f]+\))? on \d{4}-\d\d-\d\d$/$1 on YYYY-MM-DD/mg;
	return $text;
	}

sub spew {
	my( $file, $text ) = @_;
	open my $fh, '>:encoding(UTF-8)', $file or die "Could not open <$file>: $!";
	print {$fh} $text;
	}
