use strict;
use Test::More 1;

require './t/lib/common.pl';
skip_without_test_data();

my $input_name   = 't/data/uuencoded.uu';
END { unlink $input_name }

my $decoded_text = "Paul is dead\n";

my $encoded_text = <<"HERE";
begin %%MODE%% %%FILE%%
-4&%U;"!I<R!D96%D"@``
`
end
HERE

my %SkipModePlatforms = map { $_, 1 } qw(MSWin32);

sub make_input_file {
	my( $filename, $mode ) = @_;
	my $output = $encoded_text;
	$output =~ s/%%FILE%%/$filename/;
	$output =~ s/%%MODE%%/$mode/;

	open my $uu, '>', $input_name;
	print { $uu } $output;
	close $uu;
	}

my( $program ) = grep { -e } map { "$_/uudecode" } qw(bin blib/uudecode);
subtest 'sanity' => sub {
	ok(   -e $program, "program <$program> exists" );
	};

subtest 'decode_to_file' => sub {
	my $output_name = 't/data/decode_to_file.txt';
	my $mode        = '664';

	unlink $input_name;
	ok( ! -e $input_name, "uu file <$input_name> is not there yet (good)" );
	make_input_file( $output_name, $mode );
	ok( -e $input_name, "uu file <$input_name> exists" );

	unlink $output_name;
	ok( ! -e $output_name, "output file <$output_name> does not exist yet" );
	system $^X, $program, $input_name;
	ok(   -e $output_name, "output file <$output_name> now exists" );

	SKIP: {
		skip "Permissions make no sense on $^O", 1
			if exists $SkipModePlatforms{$^O};
		is(
			sprintf( '%o', (stat $output_name)[2] & 0777 ),
			$mode,
			"output file has the right mode"
			);
		}

	my $output = do { local( @ARGV, $/ ) = $output_name; <> };
	close ARGV; # windows can't delete the file otherwise

	is( $output, $decoded_text, "Output in <$output_name> is right" );
	unlink $output_name or diag "Unintentionally leaving behind <$output_name>!: $!";
	};

subtest 'decode_to_stdout' => sub {
	my $output_name = '-';
	my $mode        = '664';

	unlink $input_name;
	ok( ! -e $input_name, "uu file <$input_name> is not there yet (good)" );
	make_input_file( $output_name, $mode );
	ok( -e $input_name, "uu file <$input_name> exists" );

	my $output = `"$^X" $program $input_name`;

	is( $output, $decoded_text, "standard output is the right message" );
	};

subtest 'decode_to_other_file' => sub {
	my $output_name = 't/data/decode_to_file.txt';
	my $alt_name    = 't/data/alt_uu_out.txt';
	my $mode        = '444';

	chmod 0644, grep { -e } $output_name, $alt_name; # Windows won't unlink read-only files
	unlink $output_name, $alt_name;
	ok( ! -e $output_name, "output file <$output_name> is not there (good)" );
	ok( ! -e $alt_name,    "output file <$alt_name> is not there yet (good)" );

	unlink $input_name;
	ok( ! -e $input_name, "uu file <$input_name> is not there yet (good)" );
	make_input_file( $output_name, $mode );
	ok( -e $input_name, "uu file <$input_name> exists" );

	system $^X, $program, '-o', $alt_name, $input_name;
	ok( ! -e $output_name, "output file <$output_name> is not there (good)" );
	ok(   -e $alt_name,    "output file <$alt_name> is now there (good)" );

	SKIP: {
		skip "Permissions make no sense on $^O", 1
			if exists $SkipModePlatforms{$^O};
		is(
			sprintf( '%o', (stat $alt_name)[2] & 0777 ),
			$mode,
			"output file has the right mode"
			);
		}

	my $output = do { local( @ARGV, $/ ) = $alt_name; <> };
	close ARGV; # windows can't delete the file otherwise

	is( $output, $decoded_text, "standard output is the right message" );
	chmod 0644, $alt_name; # Windows won't unlink read-only files
	unlink $alt_name or diag "Unintentionally leaving behind <$alt_name>! $!";

	subtest 'decode_to_alt_stdout' => sub {
		my $output = `"$^X" $program -o - $input_name`;
		ok( ! -e $output_name, "output file <$output_name> is not there (good)" );
		is( $output, $decoded_text, "standard output is the right message" );
		};
	};

done_testing();
