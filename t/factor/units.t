use strict;
use warnings;

BEGIN {
	*CORE::GLOBAL::exit = sub { 1 }
	}

use Test::More 0.95;

require './t/lib/common.pl';

my $class   = 'PerlPowerTools::factor';
my $program = 'bin/factor';

subtest setup => sub {
	use lib qw(.);
	require_ok( $program );
	};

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
		my $n = eval { f( 'parse_number', $input ) };
		is defined $n ? "$n" : "died: $@", $expected, "<$input> is $expected";
		}

	isa_ok f( 'parse_number', '12' ), 'Math::BigInt';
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
		my $n = eval { f( 'parse_number', $input ) };
		is $@, $expected, "<$input> has the right error";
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
		is_deeply [ f( 'parse_options', $args ) ], $expected,
			"options <@$args>";
		}

	eval { f( 'parse_options', [ qw(-x 12) ] ) };
	is $@, "illegal option -- x\n", '-x is an illegal option';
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
			is $r->{exit}, $t->{exit},   'exit status';
			};
		}
	};

done_testing();
