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

=item * the AUTHOR section has at least one paragraph, has no
indented (verbatim) paragraphs, and writes every email address as
C<< CE<lt>E<lt> E<lt>addressE<gt> E<gt>E<gt> >>

=item * a SEE ALSO section, if there is one, is a single C<=over>
bullet list

=back

The template is C<@template> below: the required sections are
C<@required>, and any other section must be in C<@template> and
appear in that order.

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
	'DIAGNOSTICS', 'STANDARDS', 'NOTES', 'NOTES FOR PATCH SENDERS',
	'CAVEATS', 'COMPATIBILITY', 'PORTABILITY', 'RESTRICTIONS',
	'BUGS', 'TODO', 'SEE ALSO', 'FURTHER READING', 'HISTORY',
	'ACKNOWLEDGEMENTS', 'THANKS', 'TYPIST',
	'AUTHOR', 'COPYRIGHT and LICENSE',
	);
my %position = map { $template[$_] => $_ } 0 .. $#template;

my @excluded = qw(
	arch dc id kill mimedecode strings sum tar tty whois xargs
	factor
	perldoc perlpowertools
	);
my %excluded = map { $_ => 1 } @excluded;

my %todo = (
	# These have no COPYRIGHT and LICENSE section yet because their
	# license hasn't been settled. ppt's metadata license is empty.
	required => [qw(
		fmt fold ppt sort test
	)],
	allowed  => [qw(
		sort
	)],
	name     => [qw(
	)],
	order    => [qw(
	)],
	author   => [qw(
		apply arithmetic awk banner basename bc cal cat chgrp ching
		chmod chown cmp col colrm comm cp cut date du echo env expand
		expr false find fish fortune from glob hangman head install join
		ln lock look ls mail maze mkdir moo morse nl od par paste patch
		pig ping pom ppt pr primes printenv printf pwd rain random rev rm
		rmdir robots shar sleep spell split tac tail tee touch tr true
		tsort uname unexpand uniq unpar unshar uuencode wc what which
		whoami words wump yes
	)],
	see_also => [qw(
		asa awk ching clear colrm deroff find fold install join look
		mkfifo od par patch pom printf shar sort spell split tail test
		tsort uname uniq unpar unshar wc whoami
	)],
	);
my %is_todo = map {
	my $check = $_;
	( $check => { map { $_ => 1 } @{ $todo{$check} } } )
	} keys %todo;

foreach my $file ( sort glob 'bin/*' ) {
	my $program = basename( $file );
	next if $excluded{$program};
	next if $program =~ m/\.bak\z/;  # stray local backups, not programs
	subtest $program => sub { check_program( $file, $program ) };
	}

done_testing();

sub check_program {
	my( $file, $program ) = @_;

	my( $headings, $name, $sections ) = read_pod( $file );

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

	{
	local $TODO = todo_for( author => $program );
	my @problems = author_problems( $sections->{'AUTHOR'} );
	is_deeply( \@problems, [],
		"$program: AUTHOR is formatted as Name C<< <EMAIL> >>" );
	}

	if( exists $sections->{'SEE ALSO'} ) {
		local $TODO = todo_for( see_also => $program );
		my @types = map { $_->[0] } @{ $sections->{'SEE ALSO'} };
		is_deeply( \@types, ['over-bullet'],
			"$program: SEE ALSO is a single bullet list" );
		}
	}

# Return a list of problems with an AUTHOR section's nodes, or the empty
# list if there are none.
sub author_problems {
	my( $nodes ) = @_;
	return 'no AUTHOR section' unless defined $nodes;
	return 'AUTHOR has no paragraphs' unless @$nodes;

	my @problems;
	foreach my $node ( @$nodes ) {
		push @problems, 'AUTHOR has an indented paragraph'
			if $node->[0] eq 'Verbatim';
		my $text = without_formatted_addresses( $node );
		push @problems, "unformatted address <$1>"
			while $text =~ m/([\w.+-]+\@[\w-]+(?:\.[\w-]+)+)/g;
		}

	return @problems;
	}

# Flatten a node to text, leaving out every C<< <address> >>.
sub without_formatted_addresses {
	my( $node ) = @_;
	return $node unless ref $node;
	return '' if $node->[0] eq 'C'
		and flatten( $node ) =~ m/\A<[^<>\s]+\@[^<>\s]+>\z/;
	join '', map { without_formatted_addresses( $_ ) } @$node[ 2 .. $#$node ];
	}

sub todo_for {
	my( $check, $program ) = @_;
	$is_todo{$check}{$program} ? "$program does not pass '$check' yet" : undef;
	}

sub read_pod {
	my( $file ) = @_;

	my $root  = Pod::Simple::SimpleTree->new->parse_file( $file )->root;
	my @nodes = @$root[ 2 .. $#$root ];

	my( @headings, $name, %sections, $current );
	foreach my $i ( 0 .. $#nodes ) {
		unless( $nodes[$i][0] eq 'head1' ) {
			push @$current, $nodes[$i] if defined $current;
			next;
			}
		my $heading = flatten( $nodes[$i] );
		push @headings, $heading;
		$current = exists $sections{$heading} ? undef : ( $sections{$heading} = [] );
		if( $heading eq 'NAME' and ! defined $name and $i < $#nodes ) {
			$name = flatten( $nodes[$i + 1] );
			}
		}

	return ( \@headings, $name, \%sections );
	}

sub flatten {
	my( $node ) = @_;
	join '', map { ref $_ ? flatten( $_ ) : $_ } @$node[ 2 .. $#$node ];
	}
