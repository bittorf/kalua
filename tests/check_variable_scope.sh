#!/bin/sh
#
# prueft die Variablen-Konventionen in Shell-Skripten:
#  - local-Variablen strikt kleingeschrieben (^[a-z_][a-z0-9_]*$)
#  - globale Variablen strikt GROSS (^[A-Z_][A-Z0-9_]*$)
#  - nur lokal verwendete Variablen muessen 'local' sein
#
# benoetigt: shfmt (--to-json), jq, awk (POSIX)
# Aufruf:   tests/check_variable_scope.sh [--warn-only] [--list DATEI] [DATEI...]

SCOPE_TMPDIR=

usage()
{
	printf '%s\n' "usage: $0 [--warn-only] [--list FILE] [FILE...]" >&2
}

run_check()
{
	local testdir warn_only list_file allowfile jq_filter awk_filter
	local shfmt_bin jq_bin awk_bin missing
	local tmpdir records outfile sources astfile parse_errors awk_rc file

	testdir="$( cd "$( dirname "$0" )" && pwd )" || exit 2
	warn_only=
	list_file=
	allowfile="$testdir/variable_scope.allow"
	jq_filter="$testdir/variable_scope.jq"
	awk_filter="$testdir/variable_scope.awk"

	while [ -n "$1" ]; do
		case "$1" in
			'--warn-only')
				warn_only='true'
			;;
			'--list')
				shift
				[ -n "$1" ] || { usage; exit 2; }
				list_file="$1"
			;;
			'--help'|'-h')
				usage
				exit 0
			;;
			'--')
				shift
				break
			;;
			-*)
				usage
				exit 2
			;;
			*)
				break
			;;
		esac
		shift
	done

	shfmt_bin="$( command -v shfmt 2>/dev/null )"
	if [ -z "$shfmt_bin" ] && [ -x "$HOME/go/bin/shfmt" ]; then
		shfmt_bin="$HOME/go/bin/shfmt"
	fi
	jq_bin="$( command -v jq 2>/dev/null )"
	awk_bin="$( command -v awk 2>/dev/null )"

	missing=
	[ -n "$shfmt_bin" ] || missing="$missing shfmt"
	[ -n "$jq_bin" ] || missing="$missing jq"
	[ -n "$awk_bin" ] || missing="$missing awk"
	if [ -n "$missing" ]; then
		printf '%s\n' "$0: missing required tool(s):$missing" >&2
		printf '%s\n' "  hints: shfmt (Debian 'shfmt' or ~/go/bin/shfmt), jq (Debian 'jq'), awk (Debian 'gawk'/'mawk')" >&2
		exit 2
	fi
	"$shfmt_bin" --help 2>&1 | grep -q -- '--to-json' || {
		printf '%s\n' "$0: shfmt does not support --to-json: '$shfmt_bin'" >&2
		exit 2
	}

	[ -r "$jq_filter" ] || { printf '%s\n' "$0: missing '$jq_filter'" >&2; exit 2; }
	[ -r "$awk_filter" ] || { printf '%s\n' "$0: missing '$awk_filter'" >&2; exit 2; }
	[ -r "$allowfile" ] || allowfile=

	tmpdir="$( mktemp -d "${TMPDIR:-/tmp}/variable_scope.XXXXXX" )" || exit 2
	SCOPE_TMPDIR="$tmpdir"
	trap 'rm -fR "$SCOPE_TMPDIR"' EXIT HUP INT TERM

	records="$tmpdir/records"
	outfile="$tmpdir/out"
	sources="$tmpdir/sources"
	astfile="$tmpdir/ast.json"
	: >"$records"
	: >"$sources"

	if [ -n "$list_file" ]; then
		[ -r "$list_file" ] || { printf '%s\n' "$0: cannot read list '$list_file'" >&2; exit 2; }
		while IFS= read -r file; do
			[ -n "$file" ] && printf '%s\n' "$file" >>"$sources"
		done <"$list_file"
	fi
	for file in "$@"; do
		printf '%s\n' "$file" >>"$sources"
	done

	if [ ! -s "$sources" ]; then
		printf '%s\n' "$0: no input files" >&2
		exit 2
	fi

	parse_errors=0
	while IFS= read -r file; do
		[ -r "$file" ] || {
			printf '%s\n' "$0: cannot read '$file'" >&2
			parse_errors=$(( parse_errors + 1 ))
			continue
		}
		if ! "$shfmt_bin" --to-json -ln=bash - <"$file" >"$astfile"; then
			printf '%s\n' "$0: failed to parse '$file'" >&2
			parse_errors=$(( parse_errors + 1 ))
			continue
		fi
		if ! "$jq_bin" -rf "$jq_filter" --arg file "$file" <"$astfile" >>"$records"; then
			printf '%s\n' "$0: failed to convert '$file'" >&2
			parse_errors=$(( parse_errors + 1 ))
		fi
	done <"$sources"

	if [ -n "$allowfile" ]; then
		"$awk_bin" -v allowfile="$allowfile" -v sourcefiles="$sources" \
			-f "$awk_filter" "$records" >"$outfile"
	else
		"$awk_bin" -v allowfile= -v sourcefiles="$sources" \
			-f "$awk_filter" "$records" >"$outfile"
	fi
	awk_rc=$?

	[ -s "$outfile" ] && cat "$outfile"

	if [ "$parse_errors" -gt 0 ]; then
		exit 2
	fi
	if [ -n "$warn_only" ]; then
		exit 0
	fi
	[ "$awk_rc" -eq 0 ] || exit 1
	exit 0
}

run_check "$@"
