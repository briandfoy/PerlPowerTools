use strict;
use warnings;

# The tests move this clock instead of waiting. This has to come
# before anything that uses time. Without the return, Perl 5.8 makes
# this a constant, and the clock never moves.
my $now;
BEGIN {
	$now = 1000;
	*CORE::GLOBAL::time = sub () { return $now };
	}

use IO::Socket::INET;
use POSIX qw(ECONNREFUSED ETIMEDOUT);
use Test::More;

require './t/lib/common.pl';

# bin/whois gives up on connecting after 75 seconds in all, however
# many addresses the server has.

my $program = 'bin/whois';
my $class   = 'PerlPowerTools::whois';

sanity_test($program);

subtest 'load the modulino' => sub {
	require_ok "./$program";
	can_ok $class, qw(_connect_first _finish_connecting);
	} or do {
	done_testing();
	exit;
	};

# Each address says what happens to its connection: it's refused after
# some seconds, it connects, or else nothing answers
{
package # hide from PAUSE
	Local::Address;
sub new { my( $class, %args ) = @_; return bless { %args }, $class }

package # hide from PAUSE
	Local::PretendWhois;
our @ISA = ( 'PerlPowerTools::whois' );
our @seconds;
sub _finish_connecting {
	my( $self, $address, $seconds ) = @_;
	push @seconds, $seconds;
	return 1 if $address->{connects};
	$now += defined $address->{refused} ? $address->{refused} : $seconds;
	$! = defined $address->{refused} ? main::ECONNREFUSED() : main::ETIMEDOUT();
	return 0;
	}
}

my @table = (
	# description, addresses, seconds for each, seconds in all, error
	[ 'one address that never answers', [ {} ],             [ 75 ],           75, ETIMEDOUT ],
	[ 'four that never answer',         [ {}, {}, {}, {} ], [ (18.75) x 4 ],  75, ETIMEDOUT ],
	[ 'one refused right away leaves the rest more time',
		[ { refused => 0 }, {}, {} ],                       [ 25, 37.5, 37.5 ], 75, ETIMEDOUT ],
	[ 'the error is from the last one', [ {}, { refused => 1 } ], [ 37.5, 37.5 ], 38.5, ECONNREFUSED ],
	[ 'the second one connects',        [ {}, { connects => 1 }, {} ], [ 25, 25 ], 25, undef ],
	);

foreach my $row ( @table ) {
	my( $description, $addresses, $seconds, $total, $error ) = @$row;
	subtest $description => sub {
		@Local::PretendWhois::seconds = ();
		my $start  = $now;
		my $whois  = bless {}, 'Local::PretendWhois';
		my $socket = $whois->_connect_first( 'Local::Address', @$addresses );
		my $errno  = $! + 0;

		is_deeply \@Local::PretendWhois::seconds, $seconds, 'each address gets its share of the time';
		is $now - $start, $total, "it took $total seconds";
		if( defined $error ) {
			ok ! $socket, 'nothing connected';
			is $errno, $error, 'the error is right';
			}
		else {
			ok $socket && $socket->{connects}, 'it returns the one that connected';
			}
		};
	}

# A socket with a full buffer isn't ready to write, like one that is
# still connecting
subtest 'stop waiting for a socket that is never ready' => sub {
	my $listener = IO::Socket::INET->new( Listen => 1, LocalAddr => '127.0.0.1', Proto => 'tcp' )
		or plan skip_all => "Could not listen: $@";
	my $socket = IO::Socket::INET->new(
		PeerAddr => '127.0.0.1', PeerPort => $listener->sockport, Proto => 'tcp',
		) or plan skip_all => "Could not connect: $@";
	my $other = $listener->accept;

	# the other end's buffer takes some of it, so this is full once
	# nothing more fits after a pause
	$socket->blocking(0);
	my( $tries, $wrote ) = ( 50, 1 );
	while( $tries-- and $wrote ) {
		$wrote = 0;
		foreach my $size ( 65536, 1 ) {
			$wrote++ while $wrote < 5000 and defined syswrite $socket, 'x' x $size;
			}
		select undef, undef, undef, 0.1;
		}
	plan skip_all => 'Could not fill the buffer' if $wrote;

	my $whois = bless {}, $class;
	my $ready = $whois->_finish_connecting( $socket, 0.5 );
	my $errno = $! + 0;
	ok ! $ready, 'it gave up';
	is $errno, ETIMEDOUT, 'the error is a timeout';
	};

done_testing();
