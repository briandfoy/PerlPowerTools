use strict;
use warnings;

use File::Temp qw(tempdir);
use Test::More 1;

require './t/lib/common.pl';
skip_without_test_data();

my $Script = program_name();
my $Class  = 'PerlPowerTools::ppt';

sanity_test($Script);

subtest setup => sub {
	use lib qw(.);
	require_ok( $Script );
	can_ok( $Class, qw(run error output error_fh output_fh input_fh
		open_input inputs input_name encode encode_byte decode decode_line
		usage usage_message version_message exit) );
	};

# A subclass that captures output, does not exit, and reads standard
# input from a string
{
package Local::ppt;
our @ISA = ( 'PerlPowerTools::ppt' );

our( $Input, $Output, $Error, $Exit );

sub input_fh  { open my $fh, '<',  \$Input  or die; $fh }
sub output_fh { open my $fh, '>>', \$Output or die; $fh }
sub error_fh  { open my $fh, '>>', \$Error  or die; $fh }
sub exit      { $Exit = $_[1] }
}

sub run_ppt {
	my( $input, @args ) = @_;

	local $Local::ppt::Input  = defined $input ? $input : '';
	local $Local::ppt::Output = '';
	local $Local::ppt::Error  = '';
	local $Local::ppt::Exit;

	Local::ppt->run( @args );

	return {
		exit   => $Local::ppt::Exit,
		stdout => $Local::ppt::Output,
		stderr => $Local::ppt::Error,
		};
	}

my $Border = "----------\n";

subtest constants => sub {
	is( $Class->EX_SUCCESS, 0, 'EX_SUCCESS is 0' );
	is( $Class->EX_FAILURE, 1, 'EX_FAILURE is 1' );
	like( $PerlPowerTools::ppt::VERSION, qr/\A[0-9]+\.[0-9]+\z/, 'VERSION looks like a version' );
	};

subtest encode_byte => sub {
	my @table = (
		[ 'A',    "| o   .  o|\n", 'A is 1000001'           ],
		[ "\0",   "|     .   |\n", 'NUL has no holes'       ],
		[ "\x7f", "| oooo.ooo|\n", 'DEL has every hole'     ],
		[ "\xc1", "| o   .  o|\n", 'the high bit is dropped' ],
		);

	foreach my $row ( @table ) {
		my( $byte, $expected, $label ) = @$row;
		is( $Class->encode_byte( $byte ), $expected, $label );
		}

	is( $Class->encode_byte( "\xc1", 1 ), "|oo   .  o|\n", 'the high bit is punched for binary' );
	};

subtest decode_line => sub {
	my @table = (
		[ "| o   .  o|",   'A',    'a row of A'                    ],
		[ "|     .   |",   "\0",   'a row of NUL'                  ],
		[ "|oo   .  o|",   "\xc1", 'a hole in the high bit'        ],
		[ "----------",    '',     'the border is skipped'         ],
		[ "____",          '',     'underscores are skipped'       ],
		[ "  | o   .  o|", 'A',    'leading space is allowed'      ],
		[ "\t| o   .  o|", 'A',    'a leading tab is allowed'      ],
		[ "| o   .  o|\r", 'A',    'a trailing CR is allowed'      ],
		[ "junk",          undef,  'other text is invalid'         ],
		[ "",              undef,  'an empty line is invalid'      ],
		[ "| x   .  o|",   undef,  'only o and space are holes'    ],
		[ "|\to   .  o|",  undef,  'a tab is not a hole'           ],
		[ "| o  .  o|",    undef,  'too few holes before the dot'  ],
		[ "| o   .   o|",  undef,  'too many holes after the dot'  ],
		[ "| o   o  o |",  undef,  'the dot must be in its place'  ],
		[ "| o   .  o| ",  undef,  'nothing after the last bar'    ],
		);

	foreach my $row ( @table ) {
		my( $line, $expected, $label ) = @$row;
		is( $Class->decode_line( $line ), $expected, $label );
		}
	};

subtest 'encode standard input' => sub {
	my $result = run_ppt( "AB" );
	is( $result->{stdout}, $Border . "| o   .  o|\n| o   . o |\n" . $Border, 'two rows between the borders' );
	is( $result->{stderr}, '', 'no error output' );
	is( $result->{exit}, 0, 'exit status is 0' );
	};

subtest 'encode empty input' => sub {
	my $result = run_ppt( '' );
	is( $result->{stdout}, $Border x 2, 'only the two borders' );
	is( $result->{exit}, 0, 'exit status is 0' );
	};

subtest 'encode non-ASCII input' => sub {
	my $result = run_ppt( "A\xc1\xc1B" );
	is( $result->{stdout}, run_ppt( "AAAB" )->{stdout}, 'the high bit is dropped from the tape' );
	is( $result->{stderr},
		"ppt: warning: standard input has non-ASCII bytes; only the low 7 bits are punched\n",
		'one warning, naming standard input' );
	is( $result->{exit}, 0, 'exit status is still 0' );

	subtest 'one warning for the whole run' => sub {
		my $file = 't/data/ppt/non-ascii.txt';
		my $result = run_ppt( "\xc1", $file, '-' );
		my @warnings = $result->{stderr} =~ m/^(ppt: warning: .*)$/mg;
		is( scalar @warnings, 1, 'only one warning' );
		like( $warnings[0], qr/\Appt: warning: \Q$file\E has non-ASCII bytes/, 'names the first file with them' );
		};

	subtest 'ASCII input' => sub {
		my $result = run_ppt( join '', map { chr } 0 .. 0x7f );
		is( $result->{stderr}, '', 'no warning' );
		};
	};

subtest 'encode with -b' => sub {
	my $bytes  = join '', map { chr } 0 .. 0xff;
	my $result = run_ppt( $bytes, '-b' );
	is( $result->{stderr}, '', 'no warning for non-ASCII bytes' );
	is( $result->{exit}, 0, 'exit status is 0' );

	foreach my $options ( [ '-d' ], [ '-d', '-b' ], [ '-db' ] ) {
		my $decoded = run_ppt( $result->{stdout}, @$options );
		ok( $decoded->{stdout} eq $bytes, "every byte comes back with @$options" );
		is( $decoded->{exit}, 0, 'exit status is 0' );
		}

	is( run_ppt( 'AB', '-b' )->{stdout}, run_ppt( 'AB' )->{stdout}, 'the tape for ASCII is the same' );
	};

subtest 'inputs are binary' => sub {
	my $bytes = "A\r\nB\r\n";
	my $file  = tempdir( CLEANUP => 1 ) . '/crlf.txt';
	open my $out, '>:raw', $file or die "$file: $!";
	print {$out} $bytes;
	close $out;

	my $fh = $Class->open_input( $file );
	ok( $fh, 'opened the file' );
	is( join( '', <$fh> ), $bytes, 'CRLF bytes are unchanged' );
	};

subtest 'encode files' => sub {
	my @files = map { "t/data/ppt/$_" } qw(a.txt b.txt);
	my $contents = join '', map { open my $fh, '<', $_ or die "$_: $!"; local $/; <$fh> } @files;

	my $from_stdin = run_ppt( $contents );
	my $from_files = run_ppt( 'ignored', @files );
	is( $from_files->{stdout}, $from_stdin->{stdout}, 'two files encode like their concatenation' );
	is( $from_files->{exit}, 0, 'exit status is 0' );
	};

subtest 'a dash is standard input' => sub {
	my $result = run_ppt( 'A', '-' );
	is( $result->{stdout}, $Border . "| o   .  o|\n" . $Border, 'reads standard input for -' );
	};

subtest 'a missing file' => sub {
	my $missing = 't/data/ppt/does-not-exist';

	subtest encode => sub {
		my $result = run_ppt( '', $missing, 't/data/ppt/a.txt' );
		like( $result->{stderr}, qr/\Appt: can't open \Q$missing\E: /, 'reports the missing file' );
		like( $result->{stdout}, qr/\A\Q$Border\E(\|.*\|\n)+\Q$Border\E\z/, 'still encodes the other file' );
		is( $result->{exit}, 1, 'exit status is 1' );
		};

	subtest decode => sub {
		my $result = run_ppt( "| o   .  o|\n", '-d', $missing, '-' );
		like( $result->{stderr}, qr/\Appt: can't open \Q$missing\E: /, 'reports the missing file' );
		is( $result->{stdout}, 'A', 'still decodes the other input' );
		is( $result->{exit}, 1, 'exit status is 1' );
		};
	};

subtest 'decode' => sub {
	my $text = "Hello, world!\n";
	my $tape = run_ppt( $text )->{stdout};

	my $result = run_ppt( $tape, '-d' );
	is( $result->{stdout}, $text, 'decoding the tape gives back the text' );
	is( $result->{stderr}, '', 'no error output' );
	is( $result->{exit}, 0, 'exit status is 0' );

	( my $crlf_tape = $tape ) =~ s/\n/\r\n/g;
	my $crlf = run_ppt( $crlf_tape, '-d' );
	is( $crlf->{stdout}, $text, 'tape with CRLF line endings decodes too' );
	is( $crlf->{exit}, 0, 'exit status is 0' );
	};

subtest 'decode invalid input' => sub {
	my $result = run_ppt( "| o   .  o|\njunk\n| o   .  o|\n", '-d' );
	is( $result->{stdout}, 'A', 'output stops at the bad line' );
	is( $result->{stderr}, "invalid input: <<junk>>\n", 'reports the bad line' );
	is( $result->{exit}, 1, 'exit status is 1' );
	};

subtest 'options' => sub {
	subtest 'bad option' => sub {
		my $result = run_ppt( '', '-x' );
		is( $result->{stdout}, '', 'no output' );
		like( $result->{stderr}, qr/\Appt: illegal option -- x\nusage: ppt/, 'reports the option and the usage' );
		is( $result->{exit}, 1, 'exit status is 1' );
		};

	subtest '--help' => sub {
		my $result = run_ppt( '', '--help' );
		like( $result->{stdout}, qr/\Ausage: ppt \[-bd\] \[file \.\.\.\]\n/, 'usage on standard output' );
		is( $result->{stderr}, '', 'no error output' );
		is( $result->{exit}, 0, 'exit status is 0' );
		};

	subtest '--version' => sub {
		my $result = run_ppt( '', '--version' );
		like( $result->{stdout}, qr/\Appt version [0-9.]+ /, 'version on standard output' );
		is( $result->{exit}, 0, 'exit status is 0' );
		};

	subtest '-- ends the options' => sub {
		my $result = run_ppt( 'A', '--', '-' );
		is( $result->{stdout}, $Border . "| o   .  o|\n" . $Border, 'reads - as a file after --' );
		};
	};

# Run the real program in its own process, with the real standard
# input, output and exit
subtest 'command line' => sub {
	my @files = map { "t/data/ppt/$_" } qw(a.txt b.txt);
	my $input = join '', map { open my $fh, '<', $_ or die "$_: $!"; local $/; <$fh> } @files;

	my $stdin  = run_command( $Script, [], $input );
	my $result = run_command( $Script, [ @files ], undef );
	is( $result->{stdout}, $stdin->{stdout}, 'two files encode like their concatenation' );
	is( $result->{exit}, 0, 'exit status is 0' );

	my $decoded = run_command( $Script, [ '-d' ], $result->{stdout} );
	is( $decoded->{stdout}, $input, 'the tape decodes to the input' );
	is( $decoded->{exit}, 0, 'exit status is 0' );
	};

done_testing();
