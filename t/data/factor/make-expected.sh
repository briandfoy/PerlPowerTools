#!/bin/sh
#
# Make the test data for t/factor/freebsd.t by running FreeBSD's own
# factor(6). Run this on a FreeBSD machine, then copy the directory
# back into t/data/factor:
#
#	sh make-expected.sh [DIR]
#
# DIR defaults to the directory this script is in. For each case NAME
# it writes:
#
#	NAME.args        command-line arguments, one per line
#	NAME.stdin       standard input (only for cases that use it)
#	NAME.stdout.txt  what factor printed to standard output
#	NAME.stderr.txt  what factor printed to standard error
#	NAME.exit        factor's exit status
#
# A case that runs longer than TIMEOUT seconds is dropped: its files
# are removed. It also writes freebsd-source.txt, which records the
# system and factor binary that made the output. Set FACTOR to use a
# binary other than /usr/bin/factor.

set -u

dir=${1:-$(dirname "$0")}
FACTOR=${FACTOR:-/usr/bin/factor}
TIMEOUT=10

if [ ! -x "$FACTOR" ]; then
	echo "make-expected.sh: no executable $FACTOR" >&2
	exit 1
fi

if command -v timeout > /dev/null 2>&1; then
	limit="timeout $TIMEOUT"
else
	limit=""
fi

# run NAME STDIN [ARG ...]
#
# STDIN is a printf %b string, such as '12\n13\n', or - for a case
# that reads no standard input.
run() {
	name=$1
	stdin=$2
	shift 2

	: > "$dir/$name.args"
	for arg in "$@"; do
		printf '%s\n' "$arg" >> "$dir/$name.args"
	done

	rm -f "$dir/$name.stdin"
	if [ "$stdin" = - ]; then
		in=/dev/null
	else
		printf '%b' "$stdin" > "$dir/$name.stdin"
		in=$dir/$name.stdin
	fi

	$limit "$FACTOR" "$@" < "$in" \
		> "$dir/$name.stdout.txt" 2> "$dir/$name.stderr.txt"
	status=$?
	echo "$status" > "$dir/$name.exit"

	# A case that takes too long is no use as a test, so drop it.
	if [ "$status" -eq 124 ]; then
		rm -f "$dir/$name.args" "$dir/$name.stdin" \
			"$dir/$name.stdout.txt" "$dir/$name.stderr.txt" \
			"$dir/$name.exit"
		echo "make-expected.sh: dropped $name:" \
			"over ${TIMEOUT}s" >&2
	fi
}

{
	uname -a
	if command -v freebsd-version > /dev/null 2>&1; then
		echo "freebsd-version: $(freebsd-version -u)"
	fi
	echo "factor: $FACTOR"
	if ldd "$FACTOR" 2> /dev/null | grep -q libcrypto; then
		echo "libcrypto: yes"
	else
		echo "libcrypto: no"
	fi
	echo "generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
} > "$dir/freebsd-source.txt"

# Small decimal numbers.
run basic_one              - 1
run basic_two              - 2
run basic_primes           - 2 3 5 7 11 13 137 911 65521
run basic_composites       - 4 12 16 25 138 221 411 529 646 841 899 900 961
run basic_many_args        - 10 11 12 13 14 15

# The edges of the 6543-entry prime table, which ends at 65537.
run table_last_prime       - 65537
run table_last_squared     - 4295098369
run beyond_table_prime     - 65539
run beyond_table_squared   - 4295360521

# 64-bit edges and well-known numbers.
run power_of_two_64        - 18446744073709551616
run uint64_max             - 18446744073709551615
run fermat_5               - 4294967297
run fermat_6               - 18446744073709551617
run mersenne_61            - 2305843009213693951
run mersenne_67            - 147573952589676412927

# Pollard p-1 prints factors in the order it finds them.
# 51542032387 = 786433 * 65539, and 786433 - 1 = 3 * 2^18 is smooth.
run pollard_out_of_order   - 51542032387
run pollard_prime_squared  - 618476863489
run pollard_three_large    - 3378013260611593
run pollard_slow           - 1000000016000000063
run pollard_nested_split   - 321431503804105786642339769002194779

# Hex output.
run hex_output_small       - -h 2 16 255 2748
run hex_output_one         - -h 1
run hex_output_large_prime - -h 786433
run hex_output_uint64_max  - -h 18446744073709551615
run hex_output_fermat_6    - -h 18446744073709551617
run hex_output_pollard     - -h 51542032387
run hex_output_twice       - -hh 255

# Hex input.
run hex_input_prefix       - 0xff 0XFF 0x00ff
run hex_input_plus_prefix  - +0x1f
run hex_input_bare         - ff abc 1e5 DEADBEEF
run hex_input_junk         - '12ab!' 0x12g
run hex_input_with_h       - -h 0xff ff
run hex_input_negative     - 0x-5
run hex_input_negative_h   - -h 0x-5
run hex_input_one          - 0x1

# Decimal input.
run decimal_plus           - +12
run decimal_trailing_junk  - '12 34' 12.5 12xyz
run decimal_huge           - 340282366920938463463374607431768211456

# Errors and exits.
run error_negative         - -- -5
run error_plus_negative    - +-5
run error_not_a_number     - xyz
run error_zero             - 0
run error_leading_zero     - 010
run error_bare_prefix      - 0x
run error_empty_arg        - ''
run error_leading_space    - ' 12'
run error_stops_processing - 6 xyz 10
run error_dash_alone       - -
run zero_hex_exits         - 6 0x0 10

# Options.
run option_unknown         - -x 12
run option_negative_number - -5
run option_double_dash     - -- 12
run option_h_after_number  - 12 -h

# Standard input.
run stdin_basic            '12\n137\n'
run stdin_blank_lines      '\n\n12\n   \n\t\n13\n'
run stdin_leading_blanks   '  12\n\t0xff\n'
run stdin_trailing_junk    '12 34\n56abc\n'
run stdin_no_newline       '12'
run stdin_crlf             '12\r\n13\r\n'
run stdin_cr_line          '12\n\r\n13\n'
run stdin_empty            ''
run stdin_zero             '6\n0\n10\n'
run stdin_hex_zero_exits   '6\n0x0\n10\n'
run stdin_bad              '6\nxyz\n10\n'
run stdin_hex_flag         '255\n0xabc\n' -h
run stdin_uint64_max       '18446744073709551615\n'

# fgets reads at most LINE_MAX - 1 (2047) bytes at a time, so this
# 2100-digit line (1 followed by 2099 zeros) arrives in two pieces.
long=1
i=1
while [ "$i" -lt 2100 ]; do
	long="${long}0"
	i=$((i + 1))
done
run stdin_long_line        "$long\n"
