#!/bin/sh

NETWORK="$1"	# e.g. <network> or 'join_all'
ACTION="$2"	# e.g. join|join_all

[ -z "$NETWORK" ] && {
	echo "Usage: $0 <network|join_all> <join>"
	echo
	echo "content will be safed in ~/.ssh/authorized_keys.\$network"
	exit 1
}

case "$NETWORK" in 
	'join'*)
		ls -l $HOME/.ssh/authorized_keys.*
		cat $HOME/.ssh/authorized_keys.* >$HOME/.ssh/authorized_keys
		echo "[OK] all networks joined"
		exit
	;;
	*)
		[ -d "/var/www/networks/$NETWORK" ] || {
			echo "network '$NETWORK' unknown - aborting"
			exit 1
		}
	;;
esac

uptime_in_seconds()
{
	cut -d'.' -f1 /proc/uptime
}

UP1="$( uptime_in_seconds )"
OUTFILE="$HOME/.ssh/authorized_keys.$NETWORK"
logger -s "[START] safing to '$OUTFILE'"

I=0
K=0
for FILE in /var/www/networks/$NETWORK/registrator/recent/* ; do {
	[ -e "$FILE" ] || continue

	. $FILE		# getting SSHPUBKEY and NODE and WIFIMAC

	I=$(( I + 1 ))	# how many keys are read
	J=1
	while [ $J -lt ${#SSHPUBKEY} ]; do {
		# convert hex2bin, always 2 bytes
		HEXBYTE="$( echo "$SSHPUBKEY" | cut -b $J,$(( J + 1 )) )"
		J=$(( J + 2 ))

		[ ${#HEXBYTE} -eq 2 ] && {
			OCTAL="$( printf "%o" "0x$HEXBYTE" )"
			eval printf "\\\\$OCTAL"
		}
	} done >"$OUTFILE.tmp"

	read -r KEY <"$OUTFILE.tmp"
	grep -q -- ^"$KEY"$ "$OUTFILE" || {
		K=$(( K + 1 ))
		logger -s "[OK] adding new/changed key for node '$NODE/$WIFIMAC' from '$FILE'"
		echo "$KEY" >>"$OUTFILE"
	}
} done

UP2="$( uptime_in_seconds )"

if [ $K -eq 0 ]; then
	logger -s "[OK] no new keys found"
else
	logger -s "[READY] safed to '$OUTFILE' in $(( UP2 - UP1 )) seconds ($I keys/$K added)"

	[ -n "$ACTION" ] && $0 "$ACTION"
fi
