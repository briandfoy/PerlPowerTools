use strict;
use warnings;

use File::Basename qw(basename);

=encoding utf8

=head1 NAME

util/build_program.pl - build a one-file program from a .PL file

=head1 SYNOPSIS

	# in bin-PL/chmod.PL
	require './util/build_program.pl';
	build_program( __FILE__, \*DATA, @ARGV );
	__DATA__
	#!/usr/bin/perl
	use PerlPowerTools::SymbolicMode;
	...

	# from the top of the repo, create bin/chmod
	% perl bin-PL/chmod.PL

=head1 DESCRIPTION

Each program has to work as a single file, but some programs share
code. Those programs are F<.PL> files in F<bin-PL/>, with the program
after C<__DATA__>. Run a F<.PL> file to create the program in F<bin/>
with a copy of the modules it uses. Do that after changing the F<.PL>
file or one of those modules, and commit the new program too.

=head2 Functions

=over 4

=item * build_program( SOURCE_FILE, FILEHANDLE, TARGET )

Read a program from FILEHANDLE and write it to TARGET. Without TARGET,
F<bin-PL/foo.PL> as the SOURCE_FILE creates F<bin/foo>. Each line like
this, at the start of a line and before any C<__END__>, turns into the
code from that module in F<lib/>:

	use PerlPowerTools::SymbolicMode;

The code is in its own block, without its Pod or anything after its
C<__END__>. Nothing is imported, so call its functions by their full
names.

This dies without writing TARGET if the program would still need to
load a C<PerlPowerTools::> module.

=cut

sub build_program {
	my( $source_file, $source_fh, $target ) = @_;
	my $name = basename( $source_file, '.PL' );
	$target = "bin/$name" unless defined $target;

	my $source = join '', map { s/\r?\n\z/\n/; $_ } <$source_fh>;
	my( $code, $rest ) = split /^(?=__END__$)/m, $source, 2;
	$rest = '' unless defined $rest;

	$code = inline_modules( $code, {} );
	die "$target: cannot inline <$1>\n"
		if $code =~ m/^[ \t]*((?:use|require)[ \t]+PerlPowerTools::.*)/m;

	$code =~ s{\A(#!.*\n)?}{
		( defined $1 ? $1 : '' ) .
		"# Generated from bin-PL/$name.PL. Edit that, then run: perl bin-PL/$name.PL\n"
		}e;

	open my $fh, '>:raw', $target or die "Could not open <$target>: $!\n";
	print {$fh} $code, $rest;
	close $fh or die "Could not write <$target>: $!\n";
	chmod 0755, $target;
	}

=item * inline_modules( CODE, SEEN )

Return CODE with the modules in place of the lines that load them. SEEN
is a hash reference of the modules that are already in the program, so
each one is there only once.

=cut

sub inline_modules {
	my( $code, $seen ) = @_;
	$code =~ s/^use (PerlPowerTools(?:::\w+)+);[ \t]*\n/
		$seen->{$1}++ ? '' : module_block( $1, $seen )
		/gme;
	return $code;
	}

=item * module_block( MODULE, SEEN )

Return the code for MODULE in a block.

=cut

sub module_block {
	my( $module, $seen ) = @_;

	my $file = join( '/', 'lib', split /::/, $module ) . '.pm';
	open my $fh, '<:raw', $file or die "Could not open <$file>: $!\n";

	my( $code, $in_pod ) = ( '', 0 );
	while( my $line = <$fh> ) {
		$line =~ s/\r?\n\z/\n/;
		if( $line =~ m/\A=([a-zA-Z]\w*)/ ) {
			$in_pod = $1 ne 'cut';
			next;
			}
		next if $in_pod;
		last if $line =~ m/\A__(?:END|DATA)__$/;
		$code .= $line;
		}
	close $fh;
	$code =~ s/\n+\z/\n/;

	return "{\n" . inline_modules( $code, $seen ) . "}\n";
	}

=back

=cut

1;
