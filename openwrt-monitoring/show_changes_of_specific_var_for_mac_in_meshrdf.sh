#!/bin/sh

FILE="$1"
MAC="$2"	# 001122334455
VARNAME="$3"
VARNAME2="$4"

[ -z "$MAC" ] && {
	echo "Usage: $0 <file|network> <mac> <varname> <varname_additionally_show>"
	exit 1
}

case "$FILE" in
	*"/"*)
		:
	;;
	*)
		FILE="/var/www/networks/$FILE/meshrdf/meshrdf.txt"
	;;
esac

unixtime2date()		# needs 'gawk' NOT the 'mawk'
{
	awk -v UNIXTIME="$1" 'BEGIN { print strftime("%c", UNIXTIME) }'
}

while read -r LINE; do {
	LINECOUNT=$(( LINECOUNT + 1 ))

	case "$LINE" in
		*"$MAC"*)		# WIFIMAC="00156d1aaebc"
			eval $LINE

			VALUE_NOW="$( eval echo \$$VARNAME )"
			[ "$VALUE_NOW" = "$VALUE_OLD" ] || {
				[ -n "$VARNAME2" ] && VARVALUE="$( eval echo \$$VARNAME2 )"
				echo "$( unixtime2date $UNIXTIME ): $VALUE_NOW $VARVALUE"
			}
			VALUE_OLD="$VALUE_NOW"
		;;
	esac

} done <"$FILE"

echo "[OK] checked ${LINECOUNT:-0} lines in file '$FILE'"

[ -n "$LINE" ] && {
	echo "never found data for device '$MAC'"
}
