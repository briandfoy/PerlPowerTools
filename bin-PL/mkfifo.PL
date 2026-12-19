#!/usr/bin/perl
use strict;
use warnings;

require './util/build_program.pl';
build_program( __FILE__, \*DATA, @ARGV );

__DATA__
#!/usr/bin/perl

=encoding utf8

=begin metadata

Name: mkfifo
Description: make named pipes
Author: Jeffrey S. Haemer
Author: Louis Krupp
License: perl

=end metadata

=cut


use strict;

use File::Basename qw(basename);
use POSIX "mkfifo";
use Getopt::Std;

use constant EX_SUCCESS => 0;
use constant EX_FAILURE => 1;

use constant DEFAULT_MODE => '666';

use vars qw($opt_m);

my $Program = basename($0);

getopts('m:') and @ARGV or usage();

sub usage {
	warn "$Program: [-m mode] filename...\n";
	exit EX_FAILURE;
}

use PerlPowerTools::SymbolicMode;

sub get_mode {
	my $mode = shift;
	my $real_mode;

	if ($mode =~ /^0?[0-7]{1,3}$/) {
		$real_mode = oct $mode;
	} else {
		$real_mode = oct PerlPowerTools::SymbolicMode::mod($mode, undef, DEFAULT_MODE);
	}
	if ($real_mode < 0) {
		warn "$Program: bad file mode: '$mode'\n";
		exit EX_FAILURE;
	}
	return $real_mode;
}

my $mode = defined $opt_m ? get_mode($opt_m) : (oct DEFAULT_MODE);

my $rc = EX_SUCCESS;
umask(0);
foreach my $fifo (@ARGV) {
	unless (mkfifo($fifo, $mode)) {
		warn "$Program: '$fifo': $!\n";
		$rc = EX_FAILURE;
	}
}
exit $rc;

=head1 NAME

mkfifo - make named pipes

=head1 SYNOPSIS

mkfifo "-m mode" filename ...

=head1 DESCRIPTION

=over 2

Create one or more named pipes, in the order specified,
with the mode given.

If no mode is given, create them with mode 0666, modified by the umask.

=back

=head1 OPTIONS

=over 8

=item I<-m>

The mode the fifo should be created with.

Numbers must be three octal digits (as for B<chmod(1)>.

Symbolic modes, specified the way you can for B<chmod(1)>
(such as C<g+w>) are also acceptable.

=item I<filename ...>

One or more fifo names to create

=back

=head1 SEE ALSO

=over 4

=item * chmod(1)

=item * umask(1)

=item * mkfifo(2)

=back

=head1 AUTHOR

Jeffrey S. Haemer and Louis Krupp

=head1 COPYRIGHT and LICENSE

This program is copyright by Jeffrey S. Haemer and Louis Krupp.

This program is free software; you can redistribute it and/or modify
it under the same terms as Perl itself.

=cut
