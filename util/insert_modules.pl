#!/usr/bin/perl
package PerlPowerTools::insert_modules;
use strict;
use warnings;

use File::Basename qw(basename);
use File::Spec::Functions qw(catfile);
use POSIX qw(strftime);

exit( __PACKAGE__->run(@ARGV) ) unless caller;

=encoding utf8

=head1 NAME

util/insert_modules.pl - create one-file programs from the files in bin-PL

=head1 SYNOPSIS

	# from the top of the repo
	% perl util/insert_modules.pl

=head1 DESCRIPTION

Each program has to work as a single file, but some programs share
code. The sources for those programs are in F<bin-PL/>, and each one
has a line like this for each module it needs:

	use PerlPowerTools::SymbolicMode;

For each file in F<bin-PL/>, this replaces those lines with the text of
the modules and writes the program to F<bin/>, so F<bin-PL/chmod.PL>
creates F<bin/chmod>. Do this after changing a file in F<bin-PL/> or a
module, and commit the new programs too.

The C<use> has to be on a line by itself, without an import list.
Nothing is imported, so call the module's functions by their full names,
such as C<PerlPowerTools::SymbolicMode::mod>.

=head2 Modules

The modules are in F<lib/PerlPowerTools/>. Put the package in a C<BEGIN>
block so it doesn't affect the rest of the program, and put a comment
after the block:

	BEGIN {
	## generator
	package PerlPowerTools::SymbolicMode;
	...
	}

	## do not insert into programs

	1;

The last comment and everything after it stay out of the programs. The
C<## generator> comment turns into one that shows where the text came
from, the last commit that changed that file, and the date that this
created the program:

	# Inserted from lib/PerlPowerTools/SymbolicMode.pm (commit bea6c698) on 2026-12-29

Commit a change to a module before you run this. Otherwise, the comment
has the commit before that change. If git can't find a commit, the
comment doesn't have that part.

=head2 Problems

This warns about a file it can't read or write and a module it can't
find, then goes on to the next one. It might still write that program,
either empty or with the C<use> line still in it. The exit status is 0
even then, so fix the problem and run this again if there are any
warnings.

=head2 Methods

=over 4

=item * run

Create all of the programs, and return the exit status, which is 0.

=cut

sub run {
	my( $class ) = @_;
	my $exit_code = 0;

	foreach my $source ( glob( catfile 'bin-PL', '*.PL' ) ) {
		my $target    = catfile 'bin', basename( $source, '.PL' );
		my $PL_text   = $class->slurp($source);
		my $new_text  = $class->insert_modules($PL_text);
		$class->spew( $new_text, $target );
		}

	return $exit_code;
	}

=item * insert_modules( TEXT )

Return TEXT with the text of the modules in place of the lines that load
them. If there's a problem with a module, warn and leave its line alone.

=cut

sub insert_modules {
	my( $class, $PL_text ) = @_;

	my( @modules ) = $PL_text =~ m/use PerlPowerTools::(\w+)/g;

	foreach my $module ( @modules ) {
		my $module_file = catfile 'lib', 'PerlPowerTools', "$module.pm";
		unless( -e $module_file ) {
			warn "Did not find $module_file\n";
			}
		my $module_text = $class->slurp( $module_file );
		unless( length $module_text ) {
			warn "Could not read text for $module";
			next;
			}

		$module_text =~ s/^## do not insert.*//ms;

		# always use / here so the programs are the same on every system
		my $comment = "# Inserted from lib/PerlPowerTools/$module.pm";
		my $sha = $class->last_commit( $module_file );
		$comment .= " (commit $sha)" if defined $sha;
		$comment .= ' on ' . strftime( '%Y-%m-%d', localtime );
		$module_text =~ s/^## generator$/$comment/m;

		$PL_text =~ s/^use PerlPowerTools::$module;$/$module_text/m;
		}

	return $PL_text;
	}

=item * last_commit( FILE )

Return the short SHA of the last commit that changed FILE. If git can't
find one, return undef.

=cut

sub last_commit {
	my( $class, $file ) = @_;
	my $output = `git log -1 --format=%h -- $file 2>&1`;
	return unless defined $output;
	my( $sha ) = $output =~ m/\A([0-9a-f]+)$/;
	return $sha;
	}

=item * slurp( FILE )

Return the text of FILE. If there's a problem, warn and return nothing.

=cut

sub slurp {
	my( $class, $file ) = @_;
	my $fh;
	unless( open $fh, '<:encoding(UTF-8)', $file ) {
		warn "Could not open <$file>: $!\n";
		return;
		}

	local $/;
	my $text = <$fh>;
	return $text;
	}

=item * spew( TEXT, FILE )

Write TEXT to FILE, make it executable, and return true. If there's a
problem, warn and return nothing.

=back

=cut

sub spew {
	my( $class, $text, $file ) = @_;
	my $fh;
	unless( open $fh, '>:encoding(UTF-8)', $file ) {
		warn "Could not open <$file>: $!\n";
		return;
		}

	print {$fh} $text;
	chmod 0755, $file;
	return 1;
	}

=head1 AUTHOR

brian d foy C<< <briandfoy@pobox.com> >>

=head1 COPYRIGHT and LICENSE

This program is available under the Artistic License 2.0.

=cut

1;
