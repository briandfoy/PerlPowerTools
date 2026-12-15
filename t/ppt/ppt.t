use strict;
use warnings;
use Test::More;

require './t/lib/common.pl';
skip_without_test_data();

my $Script = program_name();

compile_test($Script);
sanity_test($Script);

my @files = map { "t/data/ppt/$_" } qw(a.txt b.txt);

subtest 'encodes every file' => sub {
	my $input = join '', map { open my $fh, '<', $_ or die "$_: $!"; local $/; <$fh> } @files;
	my $stdin  = run_command( $Script, [], $input );
	my $result = run_command( $Script, [ @files ], undef );
	is( $result->{stdout}, $stdin->{stdout}, 'two files encode like their concatenation' );
	is( $result->{exit}, 0, 'exit status is 0' );
	};

done_testing();
