#!/usr/bin/perl
use strict;
use warnings;

require './util/build_program.pl';
build_program( __FILE__, \*DATA, @ARGV );

__DATA__
#!/usr/bin/perl

=encoding utf8

=begin metadata

Name: mkdir
Description: create directories
Author: Abigail, perlpowertools@abigail.be
License: perl

=end metadata

=cut


use strict;

use File::Basename qw(basename);
use File::Spec;
use Getopt::Std qw(getopts);

our $VERSION = '1.7';
my $Program = basename($0);

my %options;
getopts('m:p', \%options) or usage();
usage() unless @ARGV;

use constant EX_SUCCESS => 0;
use constant EX_ERROR   => 1;
use constant EX_USAGE   => 2;

$SIG{__WARN__} = sub { print { *STDERR } "$Program: @_" };
$SIG{__DIE__}  = sub { print { *STDERR } "$Program: @_"; exit EX_ERROR };

sub VERSION_MESSAGE {
	print "$Program version $VERSION\n";
	exit EX_SUCCESS;
}

sub usage {
	print { *STDERR } "usage: $Program [-p] [-m mode] directory ...\n";
	exit EX_USAGE;
}

my $symbolic = 0;
if (defined $options{'m'}) {
	if (length($options{'m'}) == 0) {
		warn "invalid mode\n";
		exit EX_ERROR;
	}
	$symbolic = 1 if $options{'m'} =~ /[^0-7]/;
}

my $rc = EX_SUCCESS;
DIRS: foreach my $dir (@ARGV) {
    if ($options{'p'}) {
        my @subdir = split_dir($dir);
	$dir = shift @subdir;
	my $ok = create_dir($dir, 0);
        next DIRS unless $ok;
	foreach my $d (@subdir) {
            $ok = create_dir($d, 1);
            next DIRS unless $ok;
	}
    } else {
        create_dir($dir, 0);
    }
}
exit $rc;

sub create_dir {
    my ($dir, $intermediate) = @_;

    # Existing directories don't create a warning when -p is in effect.
    return 1 if $options{'p'} && -d $dir;

    # Umask is applied on mkdir.
    mkdir $dir => 0777 or do {
        warn "cannot create directory '$dir': $!\n";
        $rc = EX_ERROR;
        return;
    };

    # Special case the intermediate directories.
    if ($intermediate) {
        # Get the current permissions of the directory; in oct.
        my @st = stat $dir;
        unless (@st) {
            # Skip to next directory of arg list.
            # The tests for @ARGV aren't really necessary.
            shift while @ARGV && $ARGV[0][1];
            shift if    @ARGV;
            warn "stat on $dir failed: $!\n";
            $rc = EX_ERROR;
            return;
        }
        # Turn on write and search permission for the user.
        my $mode = $st[2];
        $mode |= 3 << 6;
        chmod $mode => $dir or do {
            warn "chmod on $dir failed: $!\n";
            $rc = EX_ERROR;
            # Skip to next directory of arg list.
            # The tests for @ARGV aren't really necessary.
            shift while @ARGV && $ARGV[0][1];
            shift if    @ARGV;
            return;
        };

        # -m has no effect on intermediate directories created due to -p.
        return 1;
    }

    return 1 unless exists $options{'m'};

    my $realmode = $options{'m'};
    if ($symbolic) {
        $realmode = PerlPowerTools::SymbolicMode::mod($options{'m'}, undef, '777') or
                       die "invalid mode: $options{m}\n";
    }
    chmod oct($realmode) => $dir or warn "$!\n";
    return 1;
}

sub split_dir {
    my $dir = shift;

    my (@parts, @dirs);
    @parts = File::Spec->splitdir($dir);
    for (0 .. $#parts) {
        push @dirs, File::Spec->catfile(@parts[0 .. $_]);
    }
    shift @dirs if (@dirs && $dirs[0] eq ''); # absolute path
    return @dirs;
}

use PerlPowerTools::SymbolicMode;

__END__

=pod

=head1 NAME

mkdir - create directories

=head1 SYNOPSIS

B<mkdir> [B<-p>] [B<-m> I<mode>] I<directory> ...

=head1 DESCRIPTION

B<mkdir> creates directories, giving it permission B<0777>, as modified
by the current I<umask>. Directories created in the order they are given.

=head2 OPTIONS

B<mkdir> accepts the options described below.

=over 4

=item B<-p>

Create any required intermediate directories. Such directories will be
created with permission B<0777>, as modified by the current I<umask>.
In addition, the I<write> and I<execute> bits for the I<owner> of the
directory will be set. If the B<-p> option is given, existing directories
will not trigger an error.

=item B<-m> I<mode>

Create the directory with permissions as indicated by I<mode>. I<mode>
can be of any form accepted by I<chmod(1)>. Symbolic I<mode>s are
relative to an initial mode of I<a=rwx>.

=back

=head1 ENVIRONMENT

The working of B<mkdir> is not influenced by any environment variables.

=head1 STANDARDS

This implementation of I<mkdir> is compatible with the B<OpenBSD>
implementation, and is expected to be compatible with the
B<IEEE Std1003.2> aka B<POSIX.2> implementation.

=head1 AUTHOR

Abigail C<< <perlpowertools@abigail.be> >>

=head1 COPYRIGHT and LICENSE

This program is copyright by Abigail 1999.

This program is free and open software. You may use, copy, modify, distribute,
and sell this program (and any modified variants) in any way you wish,
provided you do not restrict others from doing the same.

=cut
