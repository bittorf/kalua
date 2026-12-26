#!/bin/sh

# - Ausgang:
# meshrdf.txt
# - zeilenweise durchgehen und zeitlich passend neu aufteilen in:
# meshrdf_week23.txt
# - dann jeweils 4 wochen einpacken:
# meshrdf-monthquadruple-13.tar.bz2
# - im neuen jahr, das alte in ein tar
# meshrdf-year-2010.tar
# - fertig!

FILE="$1"

[ -z "$FILE" ] && {
	echo "Usage: $0 <path_to_meshrdf.txt>"
	exit 1
}

log ()
{
	logger -s "$0: $1"
}

unixtime2week ()
{
	local unixtime="$1"

	date --date @$unixtime +%V
}

unixtime2year ()
{
	local unixtime="$1"

	date --date @$unixtime +%Y
}

unixtime_seems_plausi ()
{
	local yeardiff
	local unixtime_old="$1"
	local unixtime_new="$2"

	[ -z "$unixtime_old" ] && return 0
	[ -z "$unixtime_new" ] && return 1

	yeardiff="$(( $( unixtime2year $unixtime_new ) - $( unixtime2year $unixtime_old ) ))"
	[ $yeardiff -gt 1 -o $yeardiff -lt -1 ] && return 1

	return 0
}

compress ()
{
	local month_quadruple="$1"
	local arg1="$2"
	local week_now="$( date +%V )"		# turn of year

	[ "$week_now" = "02" ] && {
		week_now=55				# real_week - last_week_found must be >1
	}

	local file
	local list_files

	shift
	while [ -n "$arg1" ]; do {
		file="$WORKINGDIR/meshrdf_week${arg1}.txt"

		[ -e "$file" ] && {
			logger -s "adding '$file'"
			list_files="$list_files $file"
		}

		shift
		[ -z "$1" -a -n "$list_files" ] && {
			[ $(( week_now - arg1 )) -gt 1 ] && {		# only compress, if older than 1 week
			
				log "trying to .tar.bz2 $list_files"

				if tar cvjf $WORKINGDIR/meshrdf-monthquadruple-${month_quadruple}.tar.bz2 $list_files ; then
					rm $list_files
				else
					log "error during tar $list_files"
				fi
			}
		}

		arg1="$1"
	} done
}

WORKINGDIR="$( dirname "$FILE" )"
mv $FILE ${FILE}.workingcopy
touch $FILE
chmod 777 $FILE
FILE="${FILE}.workingcopy"


while read -r LINE; do {

	log "attempting to eval \"$LINE\""
	eval "$LINE"
	unixtime_seems_plausi "$UNIXTIME_OLD" "$UNIXTIME" || UNIXTIME="$UNIXTIME_OLD"

	echo "$LINE" >>"$WORKINGDIR/meshrdf_week$( unixtime2week $UNIXTIME ).txt"

	[ -n "$UNIXTIME" ] && UNIXTIME_OLD="$UNIXTIME"

} done <"$FILE" && rm "$FILE"


for WEEK_QUADRUPLE in 1 2 3 4 5 6 7 8 9 10 11 12 13; do {

	case $WEEK_QUADRUPLE in
		1) compress  1  1  2  3  4 ;;
		2) compress  2  5  6  7  8 ;;
		3) compress  3  9 10 11 12 ;;
		4) compress  4 13 14 15 16 ;;
		5) compress  5 17 18 19 20 ;;
		6) compress  6 21 22 23 24 ;;
		7) compress  7 25 26 27 28 ;;
		8) compress  8 29 30 31 32 ;;
		9) compress  9 33 34 35 36 ;;
	       10) compress 10 37 38 39 40 ;;
	       11) compress 11 41 42 43 44 ;;
	       12) compress 12 45 46 47 48 ;;
	       13) compress 13 49 50 51 52 53 ;;
	esac
} done


[ -e "$WORKINGDIR/meshrdf_week01.txt" ] && {

	[ -e "$WORKINGDIR/meshrdf-monthquadruple-13.tar.bz2" ] && {

		THISYEAR="$( date +%Y )"
		LASTYEAR="$(( THISYEAR - 1 ))"
		TARFILE="$WORKINGDIR/meshrdf-year-${LASTYEAR}.tar"

		log "finishing the hole year $LASTYEAR, tar'ing to $TARFILE"

		if tar cvf $TARFILE $WORKINGDIR/meshrdf-monthquadruple-* ; then
			rm $WORKINGDIR/meshrdf-monthquadruple-*
		else
			log "[ERR] tar cvf $TARFILE $WORKINGDIR/meshrdf-monthquadruple-*"
		fi
	}
}
