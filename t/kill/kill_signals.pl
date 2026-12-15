use strict;
use warnings;

use Config;
use Errno qw(ESRCH EINVAL);

=head1 NAME

t/kill/kill_signals.pl - the running system's signals, for the kill tests

=head1 SYNOPSIS

	require './t/kill/kill_signals.pl';

	my $table = kill_signal_table();
	my $text  = kill_expand( $table, '-l {NUM:KILL}' );

=head1 DESCRIPTION

The kill tests never hard-code a signal name or number. Everything
comes from what this perl reports in C<%Config> (C<sig_name> and
C<sig_num>), arranged the way FreeBSD's kill(1) and its libc
C<sig2str>/C<str2sig> treat the system's signals.

=over

=item * The I<canonical> name for a number is the first name that
C<%Config> gives it. C<%Config> lists aliases (C<IOT>, C<CLD>,
C<POLL>, Windows' C<BREAK>) after the real names, so the first one is
the name BSD prints.

=item * The I<listed> signals are the ones C<kill -l> prints, which
are FreeBSD's C<sys_signame> entries: every number from 1 to the
largest whose canonical name is a real name. C<NUMnn> names, which
perl makes up for numbers without a name, and the realtime range
(C<RTMIN> to C<RTMAX>) aren't listed, just as FreeBSD lists only 1 to
C<sys_nsig - 1>.

=item * C<kill -l> prints the listed names separated by spaces, with a
newline after the middle one and the last one. For K names the first
line has int((K+1)/2). With no gaps that is FreeBSD's "newline after
NSIG/2 and NSIG-1".

=item * The largest signal number is the largest in C<sig_num>, which
plays the part of FreeBSD's C<SIGRTMAX>. Anything larger is an
unknown signal.

=back

=head2 Placeholders

C<kill_expand> fills these in, and returns nothing if one names a
signal this system doesn't have, so the caller can skip the case:

	{SIGNAL_LIST}  the kill -l text (with its trailing newline, which
	               replaces the newline after the placeholder)
	{TOO_BIG}      one more than the largest signal number
	{NUM:X}        the number for name X, which may be an alias,
	               ZERO, or RTMIN+n or RTMAX-n
	{NAME:X}       the canonical name for X's number
	{LC:X}         the same, in lowercase
	{STATUS:X}     128 plus X's number, a shell's exit status for it
	{ALIAS}        the first name that is an alias for another
	{UNNAMED}      the first number below the realtime range that has
	               only a NUMnn name
	{ESRCH}        the system's text for ESRCH
	{EINVAL}       the system's text for EINVAL

=cut

sub kill_signal_table {
	my @names = split ' ', $Config{sig_name};
	my @nums  = split ' ', $Config{sig_num};

	my( %canonical, %number_of, $alias );
	my $max = 0;
	foreach my $i ( 0 .. $#names ) {
		my( $name, $num ) = ( $names[$i], $nums[$i] );
		$number_of{$name} = $num unless exists $number_of{$name};
		if( exists $canonical{$num} ) {
			$alias = $name unless defined $alias;
			}
		else {
			$canonical{$num} = $name;
			}
		$max = $num if $num > $max;
		}

	my( $rtmin, $rtmax ) = @number_of{ qw(RTMIN RTMAX) };
	my $is_real = sub {
		my( $n ) = @_;
		return 0 unless exists $canonical{$n};
		return 0 if $canonical{$n} =~ /\ANUM[0-9]+\z/;
		return 0 if defined $rtmin and defined $rtmax and $n >= $rtmin and $n <= $rtmax;
		return 1;
		};

	my @listed = grep { $is_real->($_) } 1 .. $max;

	my $unnamed;
	foreach my $n ( 1 .. ( defined $rtmin ? $rtmin - 1 : $max ) ) {
		next if $is_real->($n);
		$unnamed = $n;
		last;
		}

	return {
		max       => $max,
		canonical => \%canonical,
		number_of => \%number_of,
		listed    => \@listed,
		alias     => $alias,
		unnamed   => $unnamed,
		rtmin     => $rtmin,
		rtmax     => $rtmax,
		};
	}

# The kill -l text: the listed names, with a newline after the middle
# one and the last one.
sub kill_signal_list {
	my( $table ) = @_;
	my @names = map { $table->{canonical}{$_} } @{ $table->{listed} };
	my $first = int( ( @names + 1 ) / 2 );
	return '' unless @names;
	return join( ' ', @names[ 0 .. $first - 1 ] ) . "\n"
		. ( $first < @names ? join( ' ', @names[ $first .. $#names ] ) . "\n" : '' );
	}

# The number for NAME, which may be an alias, ZERO, or RTMIN+n or
# RTMAX-n, or nothing if this system doesn't have it.
sub kill_signal_number {
	my( $table, $name ) = @_;
	if( $name =~ /\A(RTMIN|RTMAX)(?:([+-])([0-9]+))?\z/ ) {
		my $base = $table->{ lc $1 };
		return unless defined $base;
		my $n = $base + ( defined $2 ? ( $2 eq '+' ? $3 : -$3 ) : 0 );
		return unless $n >= $table->{rtmin} and $n <= $table->{rtmax};
		return $n;
		}
	return $table->{number_of}{$name};
	}

# The canonical name for signal number N
sub kill_signal_name {
	my( $table, $n ) = @_;
	exists $table->{canonical}{$n} ? $table->{canonical}{$n} : "NUM$n";
	}

# TEXT with its placeholders filled in, or nothing if one of them
# names something this system doesn't have.
sub kill_expand {
	my( $table, $text ) = @_;
	return '' unless defined $text;

	my $missing = 0;
	my $value = sub {
		my( $key, $arg ) = @_;
		my $v;
		if( $key eq 'SIGNAL_LIST' ) { $v = kill_signal_list($table) }
		elsif( $key eq 'TOO_BIG' )  { $v = $table->{max} + 1 }
		elsif( $key eq 'ALIAS' )    { $v = $table->{alias} }
		elsif( $key eq 'UNNAMED' )  { $v = $table->{unnamed} }
		elsif( $key eq 'ESRCH' )    { local $! = ESRCH;  $v = "$!" }
		elsif( $key eq 'EINVAL' )   { local $! = EINVAL; $v = "$!" }
		else {
			my $n = kill_signal_number( $table, $arg );
			if( defined $n ) {
				$v = $key eq 'NUM'    ? $n
				   : $key eq 'NAME'   ? kill_signal_name( $table, $n )
				   : $key eq 'LC'     ? lc kill_signal_name( $table, $n )
				   : $key eq 'STATUS' ? 128 + $n
				   :                    undef;
				}
			}
		$missing++ unless defined $v;
		defined $v ? $v : '';
		};

	$text =~ s/\{SIGNAL_LIST\}\n/$value->('SIGNAL_LIST')/ge;
	$text =~ s/\{([A-Z_]+)(?::([A-Za-z0-9+-]+))?\}/$value->($1, $2)/ge;

	# undef rather than an empty list, so a list of arguments keeps
	# its places and the caller can see which one failed
	return undef if $missing;
	return $text;
	}

1;
