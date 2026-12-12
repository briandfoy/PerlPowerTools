use strict;
use warnings;

use File::Basename qw(basename);
use Pod::Simple::SimpleTree;
use Test::More;

=head1 NAME

xt/pod-structure.t - check that every program's Pod has the same layout

=head1 DESCRIPTION

For each program in F<bin/>, this checks that:

=over 4

=item * the required C<=head1> sections are present and in order

=item * every C<=head1> name is in the allowed list

=item * the NAME section looks like C<program - description>

=item * the C<=head1> sections follow the template order

=back

The template is in F<docs/plans/2026-12-11-consistent-pod.md>.
Programs in C<@excluded> are skipped completely. Programs in C<%todo>
don't pass a check yet; their failures are TODO tests until they are
fixed and removed from the list.

=cut

our $TODO;

my @required = ( 'NAME', 'SYNOPSIS', 'DESCRIPTION', 'AUTHOR',
	'COPYRIGHT and LICENSE' );
my %is_required = map { $_ => 1 } @required;

my @template = (
	'NAME', 'SYNOPSIS', 'DESCRIPTION',
	'OPTIONS', 'ENVIRONMENT', 'FILES', 'EXIT STATUS', 'EXAMPLES',
	'DIAGNOSTICS', 'STANDARDS', 'NOTES', 'CAVEATS', 'BUGS', 'SEE ALSO',
	'HISTORY',
	'AUTHOR', 'COPYRIGHT and LICENSE',
	);
my %position = map { $template[$_] => $_ } 0 .. $#template;

my @excluded = qw(
	arch dc id kill mimedecode strings sum tar tty whois xargs
	factor
	perldoc perlpowertools
	ar.bak
	);
my %excluded = map { $_ => 1 } @excluded;

my %todo = (
	required => [qw(
		ar asa base64 bc bcd cal ching clear colrm comm date deroff
		diff ed file fmt fold from glob hangman hexdump maze mkfifo nl
		ping pom ppt rm robots rot13 seq shar sort tee test time tsort
		uname unlink unshar uudecode uuencode wump
	)],
	allowed  => [qw(
		apply arithmetic asa awk base64 bc bcd cal chgrp ching chmod
		chown clear colrm find fmt fold fortune glob grep hangman
		hexdump join ln maze mkfifo nl patch pom rm robots seq shar
		sort spell test tr tsort uname uniq unlink unshar which wump
	)],
	name     => [qw(
		pom rot13
	)],
	order    => [qw(
		addbib apply asa awk basename cat ching chmod col colrm cp cut
		deroff dirname file find head install join look mkdir mkfifo
		patch pom rmdir robots sort spell tail time touch tsort uname
		uniq units wc what whoami
	)],
	);
my %is_todo = map {
	my $check = $_;
	( $check => { map { $_ => 1 } @{ $todo{$check} } } )
	} keys %todo;

foreach my $file ( sort glob 'bin/*' ) {
	my $program = basename( $file );
	next if $excluded{$program};
	subtest $program => sub { check_program( $file, $program ) };
	}

done_testing();

sub check_program {
	my( $file, $program ) = @_;

	my( $headings, $name ) = read_pod( $file );

	{
	local $TODO = todo_for( required => $program );
	my @found = grep { $is_required{$_} } @$headings;
	is_deeply( \@found, \@required,
		"$program: required headings are present and in order" );
	}

	{
	local $TODO = todo_for( allowed => $program );
	my @unknown = grep { ! exists $position{$_} } @$headings;
	is_deeply( \@unknown, [],
		"$program: every =head1 is in the allowed list" );
	}

	{
	local $TODO = todo_for( name => $program );
	like( defined $name ? $name : '', qr/\A\Q$program\E - \S/,
		"$program: NAME is 'program - description'" );
	}

	{
	local $TODO = todo_for( order => $program );
	my @known  = grep { exists $position{$_} } @$headings;
	my @sorted = sort { $position{$a} <=> $position{$b} } @known;
	is_deeply( \@known, \@sorted,
		"$program: =head1 sections follow the template order" );
	}
	}

sub todo_for {
	my( $check, $program ) = @_;
	$is_todo{$check}{$program} ? "$program does not pass '$check' yet" : undef;
	}

sub read_pod {
	my( $file ) = @_;

	my $root  = Pod::Simple::SimpleTree->new->parse_file( $file )->root;
	my @nodes = @$root[ 2 .. $#$root ];

	my( @headings, $name );
	foreach my $i ( 0 .. $#nodes ) {
		next unless $nodes[$i][0] eq 'head1';
		my $heading = flatten( $nodes[$i] );
		push @headings, $heading;
		if( $heading eq 'NAME' and ! defined $name and $i < $#nodes ) {
			$name = flatten( $nodes[$i + 1] );
			}
		}

	return ( \@headings, $name );
	}

sub flatten {
	my( $node ) = @_;
	join '', map { ref $_ ? flatten( $_ ) : $_ } @$node[ 2 .. $#$node ];
	}
