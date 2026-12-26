#!/bin/sh
[ -r '/tmp/loader' ] || {
	printf '%s\n' "ERROR: '/tmp/loader' missing - run: sudo openwrt-addons/etc/kalua_init 'test'" >&2
	exit 1
}
. /tmp/loader

# TODO:
# - find too wide functions/files with:
#   i=0; while read -r L; do i=$(( i + 1 )); test ${#L} -gt 120 && echo "$i: $L"; done <$FILE
# - local-scope varnames should be small:
#   grep 'local [A-Z]' openwrt-addons/etc/kalua/*

# TODO:
# - cgi-bin-status.sh -> html + js checker


log()
{
	logger -s -- "$1"
}

require_tools()
{
	local missing=0 tool bin hint

	for tool in git ctags shellcheck codespell shfmt jq awk tidy logger; do
		case "$tool" in
			'git') hint="install Debian package: git" ;;
			'ctags') hint="install Debian package: universal-ctags" ;;
			'shellcheck') hint="install Debian package: shellcheck" ;;
			'codespell') hint="install Debian package: codespell" ;;
			'shfmt') hint="install Debian package: shfmt (or ~/go/bin/shfmt)" ;;
			'jq') hint="install Debian package: jq" ;;
			'awk') hint="install Debian package: gawk or mawk" ;;
			'tidy') hint="install Debian package: tidy" ;;
			'logger') hint="install Debian package: bsdutils" ;;
		esac

		bin="$( command -v "$tool" 2>/dev/null )"
		if [ "$tool" = 'shfmt' ] && [ -z "$bin" ] && [ -x "$HOME/go/bin/shfmt" ]; then
			bin="$HOME/go/bin/shfmt"
		fi

		if [ -z "$bin" ]; then
			log "[ERROR] missing required tool '$tool' - $hint"
			missing=$(( missing + 1 ))
			continue
		fi

		case "$tool" in
			'ctags')
				"$bin" --version 2>/dev/null | grep -q 'Universal Ctags' || {
					log "[ERROR] broken/wrong '$tool' - $hint"
					missing=$(( missing + 1 ))
				}
			;;
			'shfmt')
				"$bin" --help 2>&1 | grep -q -- '--to-json' || {
					log "[ERROR] '$tool' does not support --to-json - $hint"
					missing=$(( missing + 1 ))
				}
			;;
			'awk')
				"$bin" 'BEGIN { exit 0 }' >/dev/null 2>&1 || {
					log "[ERROR] '$tool' is not working - $hint"
					missing=$(( missing + 1 ))
				}
			;;
			'git'|'shellcheck'|'codespell'|'jq'|'tidy')
				"$bin" --version >/dev/null 2>&1 || {
					log "[ERROR] '$tool' is broken - $hint"
					missing=$(( missing + 1 ))
				}
			;;
			*)
			;;
		esac
	done

	if [ "$( id -u )" -ne 0 ]; then
		if ! command -v sudo >/dev/null 2>&1 || ! sudo -n true >/dev/null 2>&1; then
			log "[ERROR] running as non-root needs passwordless 'sudo' (or run as root)"
			missing=$(( missing + 1 ))
		fi
	fi

	if [ ! -r 'tests/codespell-ignore-words.txt' ]; then
		log "[ERROR] missing 'tests/codespell-ignore-words.txt' - aborting"
		missing=$(( missing + 1 ))
	fi

	if [ "$missing" -gt 0 ]; then
		log "[ERROR] aborting: $missing required tool(s) missing or broken"
		return 1
	fi
	return 0
}

list_shellfunctions()
{
	local file="$1"
	local line

	_filetype shellscript "$file" || return 1

	if command -v 'ctags' >/dev/null; then
		# e.g:
		# user@box$ ctags --sort=no --language-force=sh -x openwrt-addons/etc/hotplug.d/iface/50-olsrd
		# olsrd_list_configured_interfaces function      3 openwrt-addons/etc/hotplug.d/iface/50-olsrd olsrd_list_configured_interfaces()
		# olsrd_interface_already_in_config function    22 openwrt-addons/etc/hotplug.d/iface/50-olsrd olsrd_interface_already_in_config()
		# olsrd_interface_needs_adding function         34 openwrt-addons/etc/hotplug.d/iface/50-olsrd olsrd_interface_needs_adding()
		# EOF              heredoc                      64 openwrt-addons/etc/hotplug.d/iface/50-olsrd cat >>/etc/config/network <<EOF

		ctags --sort=no --language-force=sh -x "$file" |
		 while read -r line; do {
			# myfunc   function   60 /path/to/file    myfunc () { # bla foo
			explode $line
			case "$1" in
				'EOF')
				;;
				*)
					echo "$1"
				;;
			esac
		} done
	else
		log "[ERR] please install 'ctags' ('universal-tags')"
		return 1
	fi
}

show_shellfunction_usage_count()
{
	local without_first_underliner
	echo '?/?'	# FIXME!
	return 0

	local name="$1"		# e.g. '_olsr_txtinfo'
	local kalua_name
	local occurrence_direct="$( git grep "$name" | wc -l )"		# FIXME! use ctags instead of 'git grep'
	local occurrence_nested=0

	case "$name" in
		'_'*)
			without_first_underliner="${name#_}"		#  olsr_txtinfo

			if [ -e "openwrt-addons/etc/kalua/$without_first_underliner" ]; then
				kalua_name="$without_first_underliner"		# random_username
			else
				kalua_name="$( echo "$without_first_underliner" | tr '_' ' ' )"	# olsr txtinfo
			fi

			occurrence_nested="$( git grep "$kalua_name" | wc -l )"
			echo "$occurrence_direct/$occurrence_nested"
		;;
		*)
			echo "$occurrence_direct"
		;;
	esac
}

show_shellfunction()
{
	local name="$1"
	local file="$2"

	local funcname='show_shellfunction'
	local diff line line_start line_end lines_max rc=0
	local temp_script="$TMPDIR/$funcname-$$"

	command -v 'ctags' >/dev/null || {
		log "[ERR] please install 'ctags'"
		return 1
	}

	starting_line()
	{
		local name="$1"
		local file="$2"

		# filename should end on '.sh', otherwise we must enforce detection
		ctags --sort=no --language-force=sh -x "$file" |
		 while read -r line; do {
			# myfunc   function   60 /path/to/file    myfunc () { # bla foo
			explode $line

			case "$1" in
				"$name"*)
					echo "$3"
					break
				;;
			esac
		} done
	}

	line_start="$( starting_line "$name" "$file" )"
	if isnumber "$line_start"; then
		line_end="$line_start"
		lines_max="$( wc -l <"$file" )"
#		log "[OK] debug: '$file' name: '$name' - start: $line_end - max: $lines_max"
	else
		log "[ERR] cannot find function '$name' in file '$file' line_start: '$line_start'"
		log "[ERR] grep: '$( grep -n "$name" "$file" )'"
		log "[ERR] max: $( wc -l <"$file" )"

		echo >&2 "# ---"
		cat >&2 "$file"
		echo >&2 "# ---"

		ctags --version
		return 1
	fi

	true >"$temp_script"
	chmod +x "$temp_script"

	is_parseable()
	{
		test -s "$temp_script" || return 1
		sh -c "$temp_script" 2>/dev/null
	}

	while ! is_parseable "$temp_script"; do {
		if [ $line_end -gt $lines_max ]; then
			log "[ERR] cannot find end of function '$name' in line $line_end (start: $line_start) file: $file"
			log "[ERR] script: '$( ls -l "$temp_script" )'"
			rc=1
			break
		else
			sed -n "${line_start},${line_end}p" "$file" >"$temp_script"
			line_end=$(( line_end + 1 ))
			diff=$(( line_end - line_start ))
			[ $(( diff % 100 )) -eq 0 ] && log "(function '$name' - seeking +$diff)"
		fi
	} done

	cat "$temp_script"
	rm "$temp_script"

	return $rc
}

function_seems_generated()
{
	local file="$1"
	local name="$2"

	show_shellfunction "$name" "$file" >/dev/null && {
		case "$name" in
			'copy_terms_of_use'|'generate_script'|'apply_settings'|'hostname'|'essid')
			;;
			'mytc'|'ipt'|'uci'|'mv'|'ip'|'isnumber'|'bool_true'|'_')
				# generated testfile:
				grep -q ^"# from file 'openwrt-addons/etc/kalua_init" "$file" || {
					# but needs testing in '/tmp/loader'
					return 1
				}
			;;
			'output_udhcpc_script')
				# we test the output later
			;;
			*)
				return 1
			;;
		esac

		return 0
	}
}

function_too_large()
{
	local name="$1"
	local file="$2"
	local file_origin="$3"
	local codelines
	local border=45		# bigger than 1 readable screen / lines
	local bloatlines=6	# do not count boilerplate code (see creating tempfile)

	codelines=$( wc -l <"$file" )
	codelines=$(( codelines - bloatlines ))

	[ $codelines -gt $border ] && {
		log "[attention] too large ($codelines lines) check: $name() from file '$file_origin'"
	}
}

function_too_wide()
{
	local line
	local name="$1"
	local file="$2"
	local file_origin="$3"
	local border=120	# http://richarddingwall.name/2008/05/31/is-the-80-character-line-limit-still-relevant/
	local max=0
	local i=0

	# automatically cuts off leading spaces/tabs:
	while read -r line; do {
		case "$line" in
			'#'*)	# ignore comments
			;;
			*)
				test ${#line} -gt $border && {
					i=$(( i + 1 ))
					test ${#line} -gt $max && max=${#line}
				}
			;;
		esac
	} done <"$file"

	[ $i -gt 0 ] && {
		log "[attention] too wide (>$border chars in $i lines, max $max) in $name() from file '$file_origin'"
	}
}

do_sloccount()
{
	local line

	if command -v sloccount >/dev/null; then
		echo
		log "sloccount: counting lines of code:"

		sloccount . | while read -r line; do {
			case "$line" in
				[0-9]*|*'%)'|*'):'|*' = '*|'SLOC '*)
					# only show interesting lines
					echo "$line"
				;;
			esac
		} done
	else
		log '[OK] sloccount not installed'
	fi
}

test_division_by_zero_is_protected()
{
	log "test ocurence of possible unprotected division by 0 - use e.g.: divisor_valid \$var || var=1"

	git grep ' / [^0-9]' | grep -F '$(( ' | grep -v 'divisor_valid' | grep ^'openwrt-addons' && return 1
	git grep ' % [^0-9]' | grep -F '$(( ' | grep -v 'divisor_valid' | grep ^'openwrt-addons' && return 1

	git grep ' / [^0-9]' | grep -F '$(( ' | grep -v 'divisor_valid' | grep  'apply_profile' && return 1
	git grep ' % [^0-9]' | grep -F '$(( ' | grep -v 'divisor_valid' | grep  'apply_profile' && return 1

	return 0
}

test_divisor_valid()
{
	log 'testing divisor_valid()'
	set -x

	divisor_valid && return 1
	divisor_valid '' && return 1
	divisor_valid '0' && return 1
	divisor_valid '-0' && return 1
	divisor_valid 'a' && return 1
	divisor_valid '0.1' && return 1

	divisor_valid '-1' || return 1
	divisor_valid '1' || return 1

	set +x
	return 0
}

test_isnumber()
{
	log 'testing isnumber()'
	set -x

	isnumber '-1' || return 1
	isnumber $((  65536 * 65536 )) || return 1
	isnumber $(( -65536 * 65536 )) || return 1

	isnumber 'A' && return 1
	isnumber && return 1
	isnumber ''  && return 1
	isnumber ' ' && return 1
	isnumber '1.34' && return 1
	isnumber "'a" && return 1	# POSIX: If the leading character is a single-quote or double-quote,
					# the value shall be the numeric value in the underlying codeset of
					# the character following the single-quote or double-quote.
					# so will not work: isnumber(){ printf '%d' "$1";}
	set +x
	return 0
}

test_explode()
{
	log 'testing explode-alias (also with asterisk)'

	mkdir "$TMPDIR/explode_test"
	cd "$TMPDIR/explode_test" || return
	touch 'foo1'		# files which will expand during globbing
	touch 'foo2'

	alias explode		# just show it

	set -x
	explode A B ./* C	# this must not glob
	set +x

	[ "$1" = 'A' -a "$4" = 'C' -a "$3" = './*' ] || {
		log "explode failed: '$1', '$4', '$3'"
		return 1
	}

	cd - >/dev/null || return
	rm -fR "$TMPDIR/explode_test"
	return 0
}

test_loader_metafunction()
{
	log "test loader_metafunction _()"
	# via _() we have some possible calls:

	# show methods (both the same output)
	# must show all lines with beginning function name
	_http '' | grep -v ^'_http_' && return 1
	_ s 'system' | grep -v ^'_system_' && return 1

	# test if function with unloaded class is loaded and 2 arguments are passed
	local out
	out="$( _system load 15min full )"
	isnumber "$out" && return 1
	out="$( _system load 15min )"
	isnumber "$out" || return 1

	# test if 'include only' works
	_system include
	# busybox/dash: _system_crashreboot is a shell function
	# bash: _system_crashreboot is a function
	out="$( LC_ALL=C type '_system_crashreboot' )"
	# avoid broken pipe: http://superuser.com/questions/554855/how-can-i-fix-a-broken-pipe-error
	echo "$out" | grep -q ' function' || return 1

	# test if 'rebuild' works (changed date-string in file - only 1 second accurate)
	sleep 1
	local hash1="$( md5sum '/tmp/loader' )"
	[ "$( id -u )" -eq 0 ] || {
		log "[ERROR] USER: '$USER' workaround needed sudo: $( ls -l '/tmp/loader' )"
		sudo chown $USER:$USER '/tmp/loader'
		log "[ERROR] see file permissions: $( ls -l /kalua/loader )"
		sudo chmod 0777 '/tmp/loader'
	}
	_ rebuild "autotest:USER:$USER:HOME:$HOME"
	local hash2="$( md5sum '/tmp/loader' )"
	test "$hash1" = "$hash2" && {
		log "[ERROR] loader-hash did not changed during rebuild: $hash1"
		return 1
	}

	# test if loader is loaded 8-)
	_ t || return 1

	# reload:
	log "[test] loader-reload"
	local autotest_path="$PATH"
	unset -f _
	_ t && return 1		# must fail
	. /tmp/loader
	PATH="$autotest_path"
	export PATH
	_ t || return 1
	log "[test] loader-reload OK: USER: $USER HOME: $HOME"

	# list classes
	if [ $( _ | wc -l ) -gt 10 ]; then
		:
	else
		log "[ERROR] too few classes:"
		_

		return 1
	fi
}

run_test()
{
	local number
	local force_file="$1"
	local shellcheck_bin ignore file tempfile filelist ip hash1 hash2
	local shfmt_bin jq_bin scope_checker scope_filelist scope_rc
	local codespell_bin codespell_ignore codespell_output codespell_rc codespell_lines
	local size1 size2 line line_stripped i list name sc_list
	local codespell_errors=0
	local codespell_file='/dev/shm/codespell.txt'
	local func_too_large=0
	local func_too_wide=0
	local count_files=0
	local count_functions=0
	local good='true'
	local tab='	'
	local functions_overall=0 functions_checked=0

	: >"$codespell_file"
	require_tools || return 1
	codespell_bin="$( command -v codespell 2>/dev/null )" || return 1
	codespell_ignore='tests/codespell-ignore-words.txt'

	log "echo '\$HARDWARE' + '\$SHELL' + '\$USER' + diskspace"
	echo "'$HARDWARE' + '$SHELL' + '$USER'"
	df

	test_isnumber || return 1
	test_divisor_valid || return 1
	test_explode || return 1
	test_loader_metafunction || return 1
	test_division_by_zero_is_protected || return 1

	log 'testing firmware get_usecase'
	echo 'Standard,debug,VDS,OLSRd2,kalua@41eba50,FeatureXY' >"$TMPDIR/test"
	[ "$( _firmware get_usecase '' "$TMPDIR/test" )" = 'Standard,debug,VDS,OLSRd2,kalua,FeatureXY' ] || return 1
	rm "$TMPDIR/test"

	log 'building/testing initial NETPARAM'
	_netparam check
	if [ -e "$TMPDIR/NETPARAM" ]; then
		if grep -qv '='$ "$TMPDIR/NETPARAM"; then
			# show good vars
			grep -v '='$ "$TMPDIR/NETPARAM"
		else
			log "missing at least 1 filled vars in '$TMPDIR/NETPARAM'"
			cat "$TMPDIR/NETPARAM"
			return 1
		fi
	else
		log "missing '$TMPDIR/NETPARAM'"
		return 1
	fi

	log '_net get_external_ip'
	_net get_external_ip

	log '_net my_isp'
	_net my_isp

	log "list=\"\$( ls -1R . )\""
	list="$( ls -1R . )"

	log "_list count_elements \"\$list\""
	_list count_elements "$list" || return 1
	isnumber "$( _list count_elements "$list" )" || return 1

	log "_list random_element \"\$list\""
	_list random_element "$list" || return 1

	log "_system architecture"
	_system architecture || return 1

	log "_system ram_free"
	_system ram_free || return 1
	isnumber "$( _system ram_free )" || return 1

	log '_filetype detect_mimetype /tmp/loader'
	_filetype shellscript /tmp/loader || return 1
	_filetype detect_mimetype /tmp/loader || return 1
	[ "$( _filetype detect_mimetype '/tmp/loader' )" = 'text/x-shellscript' ] || return 1

	log '_system load 1min full ; _system load'
	_system load 1min full || return 1
	_system load || return 1

	log "ctags-version: '$( ctags --version )'"
	log "path: $PATH"

	tempfile='/dev/shm/testfile'
	shellcheck_bin="$( command -v shellcheck )"
	[ -e ~/.cabal/bin/shellcheck ] && shellcheck_bin=~/.cabal/bin/shellcheck

	if [ -z "$shellcheck_bin" ]; then
		log "[ERROR] required tool 'shellcheck' missing - aborting"
		return 1
	else
		$shellcheck_bin --version
		# SC1090: Can't follow non-constant source. Use a directive to specify location.
		# SC1091: Not following: /tmp/loader was not specified as input (see shellcheck -x).
		#
		# SC2016: echp '$a' => Expressions don't expand in single quotes, use double quotes for that.
		# SC2029: ssh "$serv" "command '$server_dir'" => Note that, unescaped, this expands on the client side.
		# SC2031: FIXME! ...in net_local_inet_offer()
		# SC2046: eval $( _http query_string_sanitize ) Quote this to prevent word splitting.
		# SC2086: ${CONTENT_LENGTH:-0} Double quote to prevent globbing and word splitting.
		#  - https://github.com/koalaman/shellcheck/issues/480#issuecomment-144514791
		# SC2155: local var="$( bla )" -> losing returncode
		#  - https://github.com/koalaman/shellcheck/issues/262
		# SC2166: Prefer [ p ] && [ q ] as [ p -a q ] is not well defined.

		shellsheck_ignore()
		{
			printf 'SC1090,SC1091,'
			printf 'SC2016,SC2029,SC2031,SC2046,SC2086,SC2155,SC2166,'
			printf 'SC2010,SC2012,SC2013,SC2059,SC2116,SC2119,SC2120,'
			printf 'SC2153,SC2211,SC2227,SC2231,SC2240,'
			printf 'SC2254,SC2317,SC3028,SC3045,SC3058'
		}

		log "testing with '$shellcheck_bin', ignoring: $( shellsheck_ignore )"
		filelist='/dev/shm/filelist'

		# first entry:
		echo >"$filelist" '/tmp/loader'

		mkdir -p '/dev/shm/generated_files'
		. openwrt-addons/etc/init.d/S51crond_fff+ >/dev/null
		file='/dev/shm/generated_files/output_udhcpc_script'
		output_udhcpc_script >"$file"
		echo >>"$filelist" "$file"

		ip="$( _net get_external_ip )"
		log "html: _weblogin htmlout_loginpage | ip=$ip"	# omit 2 lines header
		file='/dev/shm/generated_files/weblogin_htmlout_loginpage'
		_weblogin htmlout_loginpage '' '' '' '' "http://$ip" '(cache)' | tail -n+3 >"$file"
		echo >>"$filelist" "$file"

		log "html: userdb"
		file='/dev/shm/generated_userdb'
		openwrt-addons/www/cgi-bin/userdb | tail -n+3 >"$file"	# omit 2 lines header
		echo >>"$filelist" "$file"

		# collect all shellscripts:
		find >>"$filelist" 'tests' 'openwrt-addons' 'openwrt-build' 'openwrt-monitoring' -type f -not -iwholename '*.git*'

		$shellcheck_bin --help 2>"$tempfile"
		grep -q 'external-sources' "$tempfile" && shellcheck_bin="$shellcheck_bin --external-sources"
		log "[OK] shellcheck call: $shellcheck_bin ..."

		[ -n "$force_file" -a -e "$force_file" ] && {
			log "[OK] enforcing check of only '$force_file'"
			echo "$force_file" >"$filelist"
		}

		# count shell-functions (same filter like next loop)
		while read -r file; do {
			[ "$( _filetype detect_mimetype "$file" )" = 'text/x-shellscript' ] || continue

			case "$file" in
				'openwrt-build/mybuild.sh'|'openwrt-monitoring/meshrdf_generate_table.sh')
					log "[OK] ignoring '$file' (FIXME)"
				;;
				*)
					for name in $( list_shellfunctions "$file" ); do {
						functions_overall=$(( functions_overall + 1 ))
					} done
				;;
			esac
		} done <"$filelist"
		log "[OK] will check $functions_overall shell-functions"

		while read -r file; do {
			case "$file" in
				'openwrt-build/mybuild.sh'|'openwrt-monitoring/meshrdf_generate_table.sh')
					log "[OK] ignoring '$file' - deprecated/unused/too_buggy"
					continue
				;;
				'openwrt-monitoring/'*)
					ignore="$( shellsheck_ignore ),SC2010,SC2012,SC2034,SC2044,SC2045,SC2062"
				;;
				'openwrt-build/apply_profile.code.definitions'|'openwrt-build/build.sh')
					# SC2034: VAR appears unused. Verify it or export it
					ignore="$( shellsheck_ignore ),SC2034"
				;;
				'/tmp/loader')
					# SC2015: Note that A && B || C is not if-then-else....
					# SC2034: VAR appears unused. Verify it or export it
					ignore="$( shellsheck_ignore ),SC2015,SC2034"
				;;
				*)
					ignore="$( shellsheck_ignore )"
				;;
			esac

			case "$( _filetype detect_mimetype "$file" )" in
				'text/html')
					case "$file" in
						*'map1.html'|*'map2.html')
							log "[OK] ignoring special html-files: $file"
						;;
						*)
							if tidy -errors "$file"; then
								log "[OK] html-tidy: $file"
							else
								log "[ERR] in html / tidy-rc: $? in file: $file"
							fi
						;;
					esac
				;;
				'text/x-shellscript')
					# strip non-printable (ascii-subset)
					# https://github.com/koalaman/shellcheck/issues/324
					tr -cd '\11\12\15\40-\176' <"$file" >"$tempfile"

					hash1="$( md5sum <"$tempfile" | cut -d' ' -f1 )"
					size1="$( wc -c <"$tempfile" )"
					cp "$file" "$tempfile"
					hash2="$( md5sum <"$tempfile" | cut -d' ' -f1 )"
					size2="$( wc -c <"$tempfile" )"

					# compare normal/stripped
					[ "$hash1" = "$hash2" ] || {
						log "[ERR] non-ascii chars in '$file', sizes: $size1/$size2"

						i=0
						while read -r line; do {
							i=$(( i + 1 ))
							size1=${#line}
							line_stripped="$( echo "$line" | tr -cd '\11\12\15\40-\176' )"
							size2=${#line_stripped}
							[ $size1 -eq $size2 ] || {
								echo "line $i: $size1 bytes: original: $line"
								echo "line $i: $size2 bytes: stripped: $line_stripped"
								echo "$line" | hexdump -C
							}
						} done <"$tempfile"
					}

					case "$file" in
						# otherwise we get https://github.com/koalaman/shellcheck/wiki/SC2034
						'openwrt-addons/etc/init.d/'*|'openwrt-build/apply_profile'*)
							# otherwise we get https://github.com/koalaman/shellcheck/wiki/SC2034
							sed -i '/^START=/d' "$tempfile"
							sed -i '/^EXTRA_COMMANDS=/d' "$tempfile"
						;;
						'openwrt-addons/etc/kalua/scheduler')
							# otherwise we get https://github.com/koalaman/shellcheck/wiki/SC2034
							sed -i '/^PID=/d' "$tempfile"
							sed -i '/^SCHEDULER/d' "$tempfile"
						;;
						'openwrt-addons/etc/kalua/mail')
							# strip non-ascii chars, otherwise the parser can fail with
							# openwrt-addons/etc/kalua/mail: hGetContents: invalid argument (invalid byte sequence)
							tr -cd '\11\12\15\40-\176' <"$file" >"$tempfile"
						;;
					esac

					# SC2119/SC2120 - references arguments, but non are ever passed:
					sed -i 's/explode \$/set -f;set +f -- \$/g' "$tempfile"

					# always source '/tmp/loader' ontop of the scripts,
					# otherwise it complains about $HOSTNAME not allowed in POSIX
					case "$file" in
						'openwrt-addons/etc/kalua/'*)
							sed -i '2{s|^|. /tmp/loader\n|}' "$tempfile"
						;;
					esac

					sc_list="$( grep '# shellcheck disable=SC[0-9]' "$tempfile" |
						     cut -d'=' -f2 |
						      tr ',' '\n' |
						       sort -u |
						        while read -r LINE; do printf '%s' "$LINE "; done )"

					[ -n "$TRAVIS" ] && log "TRAVIS: sc_list: '$sc_list' exec: $shellcheck_bin --shell=dash --exclude='$ignore' '$file'"

					# dash needed: SC2039 - do not complain about 'local'
					if $shellcheck_bin --shell=dash --exclude="$ignore" "$tempfile"; then
						if [ -n "$sc_list" ]; then
							log "[OK] shellcheck: '$file' - START: check without internal ignores: $sc_list"
							sed -i 's/# shellcheck disable=SC/# shellXXXXX disable=SC/g' "$tempfile"

							if $shellcheck_bin --shell=dash --exclude="$ignore" "$tempfile"; then
								log "[OK] shellcheck: '$file' - READY: without errors: remove SC-ignores"
							else
								log "[OK] shellcheck: '$file' - READY: check without internal ignores"
							fi
						else
							log "[OK] shellcheck: '$file'"
						fi
					else
						log "[ERROR] try $shellcheck_bin --shell=dash --exclude=$ignore '$file'"
						log "line1: '$( head -n1 "$tempfile" )'"
						log "line2: '$( head -n2 "$tempfile" | tail -n1 )'"

						case "$file" in
							'openwrt-monitoring/meshrdf_generate_table.sh')
							;;
							*)
								good='false'
							;;
						esac
					fi

					count_files=$(( count_files + 1 ))

					case "$file" in
						*'i18n')
							# remove lines with non-english words
							grep -v "de)\|ru)\|da)\|ja)\|fr)" "$tempfile" >"$tempfile.tmp"
							mv "$tempfile.tmp" "$tempfile"
						;;
						*)
						;;
					esac

					codespell_output="$( "$codespell_bin" --ignore-words="$codespell_ignore" "$tempfile" 2>&1 )"
					codespell_rc=$?

					if [ -z "$codespell_output" ] && [ "$codespell_rc" -eq 0 ]; then
						log "[OK] codespell '$file'"
					else
						log "[ERROR] try: $codespell_bin '$file' (rc: $codespell_rc)"
						good='false'
						codespell_lines=0

						if [ -n "$codespell_output" ]; then
							codespell_lines=$( printf '%s\n' "$codespell_output" | grep -c . )
							printf '%s\n' "$codespell_output"

							{
								echo "# file: $file"
								printf '%s\n' "$codespell_output" | while read -r line; do {
									echo "$line"

									number="$( echo "$line" | cut -d':' -f2 )"
									set -- $line
									sed -n "${number}p" "$tempfile" | grep --color=always -- "$2"
								} done
								echo
							} >>"$codespell_file"
						else
							codespell_lines=1
						fi
						codespell_errors=$(( codespell_errors + codespell_lines ))
					fi
				;;
				*)
					log "[IGNORE] non-shellfile '$file' kalua-MIME: $( _filetype detect_mimetype "$file" )"
					continue
				;;
			esac


			# TODO: run each function and check if we leak env vars
			# TODO: check if each function call '_class method' is allowed/possible
			for name in $( list_shellfunctions "$file" ); do {
				{
					echo '#!/bin/sh'
					echo '. /tmp/loader'
					echo

					if show_shellfunction "$name" "$file" | head -n1 | grep -q ^"[ $tab]"; then
						# TODO: do not double set
						echo "# nested function from file '$file'"
						ignore="$ignore,SC2154"		# VAR is referenced but not assigned
						ignore="$ignore,SC2034"		# VAR appears unused. Verify it or export it.
					else
						echo "# from file '$file'"
					fi

					show_shellfunction "$name" "$file" || return 1

					echo

					# otherwise we get SC2119
					if   show_shellfunction "$name" "$file" | grep -Fq "\$1"; then
						echo "$name \"\$@\""	# ...with args
					elif show_shellfunction "$name" "$file" | grep -Fq "\${1"; then
						echo "$name \"\$@\""	# ...with args
					elif show_shellfunction "$name" "$file" | grep -Fq "\$@"; then
						echo "$name \"\$@\""	# ...with args
					else
						echo "$name"		# call function without args
					fi
				} >"$tempfile"

				# SC2119/SC2120 - references arguments, but non are ever passed:
				sed -i 's/explode \$/set -f; set +f -- \$/g' "$tempfile"

				functions_checked=$(( functions_checked + 1 ))
				function_too_large "$name" "$tempfile" "$file" && func_too_large=$(( func_too_large + 1 ))
				function_too_wide  "$name" "$tempfile" "$file" && func_too_wide=$(( func_too_wide + 1 ))
				# TODO: test if file to wide

				if   function_seems_generated "$tempfile" "$name"; then
					log "[OK] --> function '$name()' - will not check, seems to be generated"
				elif $shellcheck_bin --shell=dash --exclude="$ignore" "$tempfile"; then
					log "[OK] --> function '$name()' used: $( show_shellfunction_usage_count "$name" ) times, count: $functions_checked/$functions_overall"
				else
					log "[ERROR] try $shellcheck_bin --shell=dash --exclude=$ignore '$file' -> $name()"
					good='false'

					# debug
					grep -q 'EOF' "$tempfile" && {
						log "path: $PATH pwd: $PWD"
						hexdump -C "$tempfile" | grep 'EOF'
					}

					echo '### start'
					grep -n ^ "$tempfile"
					echo '### end'
				fi

				count_functions=$(( count_functions + 1 ))
			} done

			rm "$tempfile"
		} done <"$filelist"
		rm "$filelist"
		rm -fR '/dev/shm/generated_files'

		echo
		log "[OK] checked $count_files shellfiles with $count_functions functions"
		log "[OK] hint: $func_too_large/$count_functions functions ($(( (func_too_large * 100) / count_functions ))%) are too large"
		log "[OK] hint: $func_too_wide/$count_functions functions ($(( (func_too_wide * 100) / count_functions ))%) are too wide"

	fi

	log 'variable scope / naming check'
	shfmt_bin="$( command -v shfmt 2>/dev/null )"
	[ -z "$shfmt_bin" ] && [ -x "$HOME/go/bin/shfmt" ] && shfmt_bin="$HOME/go/bin/shfmt"
	jq_bin="$( command -v jq 2>/dev/null )"
	scope_checker='tests/check_variable_scope.sh'

	if [ -z "$shfmt_bin" ] || [ -z "$jq_bin" ] || ! command -v awk >/dev/null 2>&1 || [ ! -x "$scope_checker" ]; then
		log "[ERROR] variable-scope prerequisites missing - aborting"
		return 1
	fi

	scope_filelist="$TMPDIR/variable_scope_files.$$"
	scope_rc=0
	: >"$scope_filelist"
	find tests openwrt-addons openwrt-build openwrt-monitoring -type f -not -iwholename '*.git*' |
	while IFS= read -r file; do {
		if [ "$( _filetype detect_mimetype "$file" )" = 'text/x-shellscript' ]; then
			printf '%s\n' "$file" >>"$scope_filelist"
		fi
	} done
	"$scope_checker" --list "$scope_filelist" || scope_rc=$?
	rm -f "$scope_filelist"
	if [ "$scope_rc" -eq 0 ]; then
		log "[OK] variable scope check passed"
	else
		log "[ERROR] variable scope check failed (see above)"
		good='false'
	fi

	if [ -s "$codespell_file" ]; then
		log "[ERROR] we had $codespell_errors codespell errors:"
		echo
		cat "$codespell_file"
		echo
		log "[ERROR] end of the $codespell_errors spelling mistakes"
	else
		log "[OK] detected 0 codespell mistakes"
	fi

	echo
	do_sloccount

	log 'cleanup'
	sudo rm -fR /tmp/loader /tmp/kalua "$TMPDIR/NETPARAM"
	rm -f "$codespell_file"

	log '[READY]'
	[ "$good" = 'false' ] && return 1
	return 0
}

# do not run if only included
[ -n "$1" ] && run_test "$1"
