use strict;
use warnings;

use Test::More 0.95;

require './t/lib/common.pl';

my $class   = 'PerlPowerTools::factor';
my $program = 'bin/factor';

subtest setup => sub {
	use lib qw(.);
	local $0 = $program;
	require_ok( $program );
	};

# A subclass that reads standard input from $Input, prints to $Output
# and $Error, and doesn't exit. It opens each handle the first time
# factor asks for it, so a run gets new ones when it localizes them.
{
package Local::factor;
our @ISA = ( 'PerlPowerTools::factor' );

our( $Input, $Output, $Error ) = ( '', '', '' );
our( $in_fh, $out_fh, $err_fh );

sub input_fh {
	unless( defined $in_fh ) { open $in_fh, '<', \$Input }
	$in_fh;
	}

sub output_fh {
	unless( defined $out_fh ) { open $out_fh, '>', \$Output }
	$out_fh;
	}

sub error_fh {
	unless( defined $err_fh ) { open $err_fh, '>', \$Error }
	$err_fh;
	}

sub exit { $_[1] }
}

# Call the sub NAME in the factor package with ARGS.
sub f {
	my $name = shift;
	my $code = $class->can( $name ) or die "no sub $name\n";
	$code->( @_ );
	}

subtest is_hex_str => sub {
	can_ok( $class, 'is_hex_str' ) or return;
	ok f( 'is_hex_str', $_ ), "<$_> is a hex string"
		foreach ( qw(ff 1e5 12ab!) );
	ok !f( 'is_hex_str', $_ ), "<$_> is not a hex string"
		foreach ( '123', 'xyz', '' );
	};

subtest leading_number => sub {
	can_ok( $class, 'leading_number' ) or return;
	is f( 'leading_number', '12ab', 10 ), 12, 'decimal stops at a letter';
	is f( 'leading_number', '12ab', 16 ), 4779, 'hex takes the letters';
	is f( 'leading_number', '-5', 16 ), -5, 'a leading minus is negative';
	is f( 'leading_number', 'xyz', 10 ), undef, 'no digits is undef';
	is f( 'leading_number', '-', 16 ), undef, 'a bare minus is undef';
	};

subtest 'parse_number values' => sub {
	can_ok( $class, 'parse_number' ) or return;
	my @table = (
		[ '+12'   => 12   ],
		[ '0xff'  => 255  ],
		[ '0XFF'  => 255  ],
		[ 'ff'    => 255  ],
		[ '12xyz' => 12   ],
		[ '12 34' => 12   ],
		[ '12ab!' => 4779 ],
		[ '0x-5'  => -5   ],
		[ '0x0'   => 0    ],
		[ '18446744073709551617' => '18446744073709551617' ],
		);

	foreach my $row ( @table ) {
		my( $input, $expected ) = @$row;
		local( $Local::factor::Error, $Local::factor::err_fh ) = ( '' );
		my $n = Local::factor->parse_number( $input );
		is defined $n ? "$n" : "error: $Local::factor::Error", $expected,
			"<$input> is $expected";
		}

	isa_ok( Local::factor->parse_number( '12' ), 'Math::BigInt' );
	};

subtest 'parse_number errors' => sub {
	can_ok( $class, 'parse_number' ) or return;
	my $negative = "negative numbers aren't permitted.\n";
	my @table = (
		[ '-5'  => $negative ],
		[ '+-5' => $negative ],
		[ '0'   => ": illegal numeric format.\n" ],
		[ '010' => "10: illegal numeric format.\n" ],
		[ '0x'  => ": illegal numeric format.\n" ],
		[ 'xyz' => "xyz: illegal numeric format.\n" ],
		[ ' 12' => " 12: illegal numeric format.\n" ],
		[ "0\n" => "\n: illegal numeric format.\n" ],
		);

	foreach my $row ( @table ) {
		my( $input, $expected ) = @$row;
		local( $Local::factor::Error, $Local::factor::err_fh ) = ( '' );
		my $n = Local::factor->parse_number( $input );
		is $n, undef, "<$input> is an error";
		is $Local::factor::Error, "factor: $expected", "<$input> has the right error";
		}
	};

subtest parse_options => sub {
	can_ok( $class, 'parse_options' ) or return;
	my @table = (
		[ [ qw(-hh 5)  ] => [ 1, '5' ]        ],
		[ [ qw(-- -5)  ] => [ 0, '-5' ]       ],
		[ [ qw(12 -h)  ] => [ 0, '12', '-h' ] ],
		[ [ '-'        ] => [ 0, '-' ]        ],
		[ [            ] => [ 0 ]             ],
		);

	foreach my $row ( @table ) {
		my( $args, $expected ) = @$row;
		is_deeply [ Local::factor->parse_options( $args ) ], $expected,
			"options <@$args>";
		}

	local( $Local::factor::Error, $Local::factor::err_fh ) = ( '' );
	is_deeply [ Local::factor->parse_options( [ qw(-x 12) ] ) ], [],
		'-x returns nothing';
	is $Local::factor::Error,
		"factor: illegal option -- x\nusage: factor [-h] [value ...]\n",
		'-x is an illegal option';
	};

subtest stdin_pieces => sub {
	can_ok( $class, 'stdin_pieces' ) or return;
	my $line = '1' . ( '0' x 2098 ) . "\n";
	is length $line, 2100, 'the long line is 2100 bytes';
	is_deeply [ map { length } f( 'stdin_pieces', $line ) ], [ 2047, 53 ],
		'a 2100-byte line is pieces of 2047 and 53 bytes';
	is_deeply [ f( 'stdin_pieces', "12\n" ) ], [ "12\n" ],
		'a short line is one piece';
	};

subtest table_primes => sub {
	can_ok( $class, 'table_primes' ) or return;
	my @primes = f( 'table_primes' );
	is scalar @primes, 6543, 'the table has 6543 primes';
	is_deeply [ @primes[0..4] ], [ 2, 3, 5, 7, 11 ], 'the table starts at 2';
	is $primes[-1], 65537, 'the table ends at 65537';
	};

subtest formats => sub {
	foreach my $sub ( qw(format_header format_small format_big) ) {
		can_ok( $class, $sub ) or return;
		}

	my $big = sub { Math::BigInt->new( $_[0] ) };

	is f( 'format_header', $big->(255), 1 ), '0xFF',  'hex header is uppercase';
	is f( 'format_header', $big->(255), 0 ), '255',   'decimal header';
	is f( 'format_header', $big->(-5),  1 ), '0x-5',  'negative hex header';
	is f( 'format_small',  229,         1 ), ' 0xe5', 'table factors are lowercase';
	is f( 'format_small',  229,         0 ), ' 229',  'decimal table factor';
	is f( 'format_big', $big->(786433), 1 ), ' 0xC0001', 'big factors are uppercase';
	is f( 'format_big', $big->(-1),     0 ), ' -1',      'negative big factor';
	};

subtest usage_message => sub {
	can_ok( $class, 'usage_message' ) or return;
	like $class->usage_message, qr/\Ausage: \S+ \[-h\] \[value \.\.\.\]\n\z/,
		'usage line';
	};

subtest factor_line => sub {
	can_ok( $class, 'factor_line' ) or return;
	my @table = (
		[ 2748, 1 => "0xABC: 0x2 0x2 0x3 0xe5\n" ],
		[ 1,    1 => "1: 1\n" ],
		[ 1,    0 => "1: 1\n" ],
		[ -5,   1 => "0x-5: 0x5 0x-1\n" ],
		[ -5,   0 => "-5: 5 -1\n" ],
		[ '18446744073709551615', 0 =>
			"18446744073709551615: 3 5 17 257 641 65537 6700417\n" ],
		[ '18446744073709551615', 1 =>
			"0xFFFFFFFFFFFFFFFF: 0x3 0x5 0x11 0x101 0x281 0x10001 0x663D81\n" ],
		);

	foreach my $row ( @table ) {
		my( $n, $hex, $expected ) = @$row;
		is f( 'factor_line', Math::BigInt->new( $n ), $hex ), $expected,
			"factor_line( $n, $hex )";
		}
	};

subtest 'Math::BigInt before 1.68' => sub {
	# is_neg arrived in Math::BigInt 1.68; Perl 5.8.0 to 5.8.2 have older
	no warnings qw(once redefine);
	local *Math::BigInt::is_neg = sub { die "no is_neg before 1.68\n" };
	is f( 'factor_line', Math::BigInt->new( 12 ), 0 ), "12: 2 2 3\n",
		'factor_line works without is_neg';
	};

subtest backend => sub {
	my $have_gmp = eval { require Math::BigInt::GMP; 1 };
	is( Math::BigInt->config()->{lib},
		$have_gmp ? 'Math::BigInt::GMP' : 'Math::BigInt::Calc',
		'uses GMP when it is there, and Calc otherwise' );
	};

subtest is_probable_prime => sub {
	can_ok( $class, 'is_probable_prime' ) or return;
	foreach my $n ( qw(2 3 65537 65539 786433 6700417 761838257287
		2305843009213693951) ) {
		ok f( 'is_probable_prime', Math::BigInt->new( $n ) ), "$n is prime";
		}

	# 3215031751 is a strong pseudoprime to bases 2, 3, 5, and 7, and
	# 3825123056546413051 to every prime base up to 23.
	foreach my $n ( qw(1 4 4295360521 51542032387 3215031751
		3825123056546413051) ) {
		ok !f( 'is_probable_prime', Math::BigInt->new( $n ) ), "$n is not prime";
		}
	};

# The orders come from FreeBSD's output in t/data/factor.
subtest pollard_pminus1 => sub {
	can_ok( $class, 'pollard_pminus1' ) or return;
	my @table = (
		[ '4295360521'       => [ qw(65539 65539) ]        ],
		[ '51542032387'      => [ qw(786433 65539) ]       ],
		[ '3378013260611593' => [ qw(786433 65539 65539) ] ],
		[ '18446744073709551617' => [ qw(274177 67280421310721) ] ],
		# FreeBSD prints 81379651 twice; this version doesn't
		[ '321431503804105786642339769002194779' =>
			[ qw(81379651 24385817 139439197 1161583498021) ] ],
		);

	foreach my $row ( @table ) {
		my( $n, $expected ) = @$row;
		my $big = Math::BigInt->new( $n );
		my @factors = eval { f( 'pollard_pminus1', $big ) };
		is_deeply [ map { "$_" } @factors ], $expected, "factors of $n";
		is "$big", $n, "$n is unchanged";
		}
	};

# These expectations come from the plan's Behavior section. The
# FreeBSD data in t/data/factor checks the same things in freebsd.t.
subtest run => sub {
	my @table = (
		{
		label  => 'error stops processing',
		args   => [ qw(6 xyz 10) ],
		stdout => "6: 2 3\n",
		stderr => "factor: xyz: illegal numeric format.\n",
		exit   => 1,
		},
		{
		label  => 'a zero value exits quietly',
		args   => [ qw(6 0x0 10) ],
		stdout => "6: 2 3\n",
		stderr => '',
		exit   => 0,
		},
		{
		label  => 'bad option',
		args   => [ qw(-x 12) ],
		stdout => '',
		stderr => "factor: illegal option -- x\nusage: factor [-h] [value ...]\n",
		exit   => 1,
		},
		{
		label  => 'negative number',
		args   => [ qw(-- -5) ],
		stdout => '',
		stderr => "factor: negative numbers aren't permitted.\n",
		exit   => 1,
		},
		{
		label  => 'one',
		args   => [ qw(1) ],
		stdout => "1: 1\n",
		stderr => '',
		exit   => 0,
		},
		{
		label  => 'stdin skips blanks',
		args   => [],
		stdin  => "  12\n\n \t \n\t0xff\n",
		stdout => "12: 2 2 3\n255: 3 5 17\n",
		stderr => '',
		exit   => 0,
		},
		{
		label  => 'stdin error keeps the newline',
		args   => [],
		stdin  => "6\n0\n10\n",
		stdout => "6: 2 3\n",
		stderr => "factor: \n: illegal numeric format.\n",
		exit   => 1,
		},
		{
		label  => 'stdin without a final newline',
		args   => [],
		stdin  => "12",
		stdout => "12: 2 2 3\n",
		stderr => '',
		exit   => 0,
		},
		);

	foreach my $t ( @table ) {
		subtest $t->{label} => sub {
			my $stdin = defined $t->{stdin} ? $t->{stdin} : '';
			my $r = run_command( $program, $t->{args}, $stdin );
			( my $stdout = $r->{stdout} ) =~ s/\r\n/\n/g;
			( my $stderr = $r->{stderr} ) =~ s/\r\n/\n/g;
			is $stdout,    $t->{stdout}, 'stdout';
			is $stderr,    $t->{stderr}, 'stderr';
			is $r->{exit}, $t->{exit}, "exits with FreeBSD's status";

			local $Local::factor::Input = $stdin;
			local( $Local::factor::Output, $Local::factor::Error ) = ( '', '' );
			local( $Local::factor::in_fh, $Local::factor::out_fh, $Local::factor::err_fh );
			is( Local::factor->run( @{ $t->{args} } ), $t->{exit},
				"run returns FreeBSD's status" );
			};
		}
	};

done_testing();
