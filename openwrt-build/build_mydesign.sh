#!/bin/sh

maintainer_get()
{
	local name email

	name="$( git config --global user.name )"
	email="$( git config --global user.email )"

	echo "$name <$email>"
}

write_package_description()
{
	local name="$1"
	local version="$2"
	local section="$3"
	local desc="$4"
	local source_url="$5"

	echo >'debian-binary' '2.0'

	cat >'control' <<EOF
Package: $name
Priority: optional
Version: $version
Architecture: all
Maintainer: $( maintainer_get )
Section: $section
Description: $desc
Source: $source_url
EOF
}

build_package_adblock()
{
	local network="$1"
	local version="$2"
	local name='adblock-list'
	local working_dir="/tmp/build_$name"
	local file="${name}_${version}.ipk"
	local url='http://pgl.yoyo.org/as/serverlist.php?showintro=0;hostformat=hosts'

	# TODO: add more sources
	# https://github.com/openwrt/packages/tree/d760c35224b21bc79bbb8039afdfa66a4665e356/net/adblock/files/etc/adblock

	mkdir "$working_dir"
	cd "$working_dir" || return 1

	write_package_description "$name" "$version" 'networking' "adblock-domain-list for $network - fetched @ $(date)" "$url"

	mkdir 'etc'
	wget -O - "$url" | sed -n 's/127.0.0.1 \(.*\)/\1/p' >'etc/hosts.drop'

	tar --owner=root --group=root -cvzf 'data.tar.gz' 'etc/hosts.drop'
	tar --owner=root --group=root -cvzf 'control.tar.gz' './control'
	tar --owner=root --group=root -cvzf "../$file" ./debian-binary ./control.tar.gz ./data.tar.gz

	cd ..
	rm -fR "$working_dir"
	ls -l "$file"
}

build_package_mysettings()
{
	local network="$1"
	local version="$2"
	local name='mysettings'
	local working_dir="/tmp/build_$name"
	local file="${name}_${version}.ipk"
	local url='http://www.datenkiste.org/cgi-bin/gitweb.cgi'

	mkdir "$working_dir"
	cd "$working_dir" || return 1

	write_package_description "$name" "$version" 'net' "installs additional setting for '$network'" "$url"

	touch 'postinst' && chmod 777 'postinst'
	cat >'postinst' <<EOF
#!/bin/sh
. /tmp/loader
_log it postinst daemon info "READY"
EOF

	tar --ignore-failed-read -czf ./data.tar.gz ''
	tar -cvzf 'control.tar.gz' './control' './postinst'
	tar -cvzf "../$file" './debian-binary' './control.tar.gz' './data.tar.gz'

	cd ..
	rm -fR "$working_dir"
	ls -l "$file"
}

build_package_mydesign()
{
	local myfile
	local network="$1"
	local version="$2"
	local name='mydesign'
	local working_dir="/tmp/build_$name"
	local file="${name}_${version}.ipk"
	local url='http://www.datenkiste.org/cgi-bin/gitweb.cgi'

	local bw="$HOME/Desktop/bittorf_wireless"
	local base

	mkdir -p "$working_dir"
	cd "$working_dir" || return 1

	write_package_description "$name" "$version" 'www' "design elements for network '$network'" "$url"

	mkdir 'www'
	mkdir 'www/images'
	mkdir 'www/cgi-bin'

	cp $HOME/Desktop/bittorf_wireless/kunden/Hotel_Elephant/grafiken/weblogin/button_login_de.gif  www/images/

	copy_favicon_bittorf()
	{
		local favdest="www/favicon.ico"

		cp $HOME/Desktop/bittorf_wireless/vorlagen/grafiken/weblogin/favicon.ico $favdest || echo "error favicon?!"
	}

	copy_favicon_freifunk()
	{
		wget -O www/favicon.ico "http://weimarnetz.de/favicon.ico" || echo "download favicon-fehler!"
	}

	copy_flags()		# fixme! jp=ja,dk=da
	{
		local dir="$bw/vorlagen/grafiken/weblogin/flaggen"

		cp $dir/flag_de.gif 				www/images/
		cp $dir/flag_en.gif 				www/images/
		cp $dir/flag_fr.gif				www/images/
		cp $dir/flag_ru.gif				www/images/
		cp $dir/flag_dk.gif				www/images/flag_da.gif
		cp $dir/flag_jp_16x12_2colors_websafe.gif	www/images/flag_ja.gif
	}

	copy_terms_of_use()
	{
		local userdir="$1"
		local date="$( date '+%Y %b %d' )"	# TODO: Maerz
		local short_lang meta_file

		cp "$userdir/rules_meta_de.txt"	"www/images/weblogin_rules_de_meta"
		cp "$userdir/rules_meta_en.txt"	"www/images/weblogin_rules_en_meta"
		cp "$userdir/rules_meta_fr.txt"	"www/images/weblogin_rules_fr_meta"

		for LANG in de en fr; do {
			meta_file="www/images/weblogin_rules_${LANG}_meta"
			grep -q ^"ERSTELLUNGSZEIT=" "$meta_file" && {
				sed -i '/^ERSTELLUNGSZEIT=/d' "$meta_file"
			}

			echo "ERSTELLUNGSZEIT='$date'" >>"$meta_file"
		} done

		for LANG in deutsch-ISO_8859-1 english-ISO_8859-1 france-ISO_8859-15; do {
			short_lang="$( echo $LANG | cut -b1-2 )"
			meta_file="$bw/vorlagen/nutzungsbedingungen/nutzungsbedingungen_$LANG.txt"
			DEST="www/images/weblogin_rules_${short_lang}.txt"

			sed "s/\${ERSTELLUNGSZEIT}/$date/g" "$meta_file" >"$DEST"
		} done
	}

	die()
	{
		echo "fatal error: $1"
		exit 1
	}

	copy_essentials()
	{
		copy_flags			|| die 1
		copy_favicon_bittorf		|| die 2
		copy_terms_of_use "$base"	|| die 3
	}

	case "$network" in
		example)
			# idea:
			# uses flags=standard favicon=standard usageterms=standard ...

			copy_essentials "$base"
			# /www/images/weblogin/flag_[de|en|fr].gif	# copy_flags	// Sprach-Symbole (deutsch koennte die Flagge ch|at|de sein?)
			# userdb_login_template.pdf

			# /www/images/button_login_de.gif		# Absendeknopf, farblich abgestimmt
			# /www/images/logo2.gif				# Slogan-Grafik "Galerie Hotel Leipziger Hof\nHier schlafen (surfen) sie mit einem Original"
			# /www/images/logo.gif				# Hauptlogo
			# /www/images/landing_page.txt			# http://url
			# /www/images/bgcolor.txt			# HTML z.b. '#FFD700' oder 'yellow'

			# /www/cgi-bin/userdata.txt			# default-passwoerter, format: "md5sum(${user}${pass}) kommentar"

			# /www/images/weblogin_rules_[de|en|fr_meta	# copy_terms_of_use
			# /www/images/weblogin_rules_[de|en|fr].txt	# copy_terms_of_use
		;;
		elephant)
			base="$bw/kunden/Hotel_Elephant/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/landing_page.txt"	  	www/images/
			cp "$base/logo.gif"			www/images/
			cp "$base/button_login_de.gif" 		www/images/button_login_de.gif
		;;
		galerie)
			base="$bw/kunden/galeriehotel,leipzigerhof/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/button_login_de.gif"	www/images/button_login_de.gif
			cp "$base/landing_page.txt" 	www/images/
			cp "$base/logo.gif"		www/images/
			cp "$base/logo2.gif"		www/images/
			cp "$base/bgcolor.txt"		www/images/
		;;
		zumnorde)
			base="$bw/kunden/Hotel_Zumnorde/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/button_login_de.gif"			www/images/button_login_de.gif
			cp "$base/landing_page.txt" 			www/images/
			#cp "$BASE/logo.gif"				www/images/
			cp "$base/logo-zumnorde_aus_eps_320px.gif"	www/images/logo.gif
		;;
		versilia|versiliawe|versiliaje)							# fixme! loginbutton?
			base="$bw/kunden/versilia/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/logo.gif				www/images/
			cp $base/landing_page.txt			www/images/landing_page.txt
		;;
		ejbw)
			base="$bw/kunden/EJBW/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/button_login_de.gif		www/images/
			cp $base/logo.gif			www/images/logo.gif
			cp $base/bgcolor.txt			www/images/bgcolor.txt
		;;
		rehungen)
			base="$bw/kunden/Breitband-Rehungen/grafiken/weblogin/"
			copy_essentials "$base"

			cp $base/button_login_de.gif				www/images/
			cp $base/rehungen_logo_transparent_32cols_220px.gif	www/images/logo.gif
			cp $base/bgcolor.txt					www/images/bgcolor.txt
		;;
		aschbach)
			base="$bw/kunden/cans-niko_jovicevic/Berghotel_Aschbach_WLAN-System/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/loginbutton.gif					www/images/button_login_de.gif
			cp $base/logo-Aschbach_transparent_cropped_400px_16cols.gif	www/images/logo.gif
			cp $base/bgcolor.txt						www/images/bgcolor.txt
		;;
		abtpark)
			base="$bw/kunden/Abtnaundorfer_Park/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/button_login_de.gif"			www/images/button_login_de.gif
			cp "$base/logo.gif"				www/images/logo.gif
			cp "$base/bgcolor.txt"				www/images/bgcolor.txt
			cp "$base/font_face.txt"			www/images/font_face.txt
			cp "$base/font_color.txt"			www/images/font_color.txt
		;;
		dummy)
			base="$bw/vorlagen/weblogin_design/weblogin"
			copy_essentials "$base"

			cp "$base/button_login_de.gif"			www/images/button_login_de.gif
			cp "$base/logo.gif"				www/images/logo.gif
			cp "$base/bgcolor.txt"				www/images/bgcolor.txt
			cp "$base/font_face.txt"			www/images/font_face.txt
			cp "$base/font_color.txt"			www/images/font_color.txt
		;;
		schoeneck)
			# glob does not work otherwise
			for base in "$bw/kunden/IFA Sch"*"neck/grafiken/weblogin";do :;done
			copy_essentials "$base"

			cp "$base/button_login_de.gif"			www/images/button_login_de.gif
			cp "$base/logo.gif"				www/images/logo.gif
			cp "$base/bgcolor.txt"				www/images/bgcolor.txt
			cp "$base/font_face.txt"			www/images/font_face.txt
			cp "$base/font_color.txt"			www/images/font_color.txt
		;;
		dhsylt)
			base="$bw/kunden/dorfhotel_sylt/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/button_login_de.gif"			www/images/button_login_de.gif
			cp "$base/generic-dorfhotel.gif"		www/images/logo.gif
			cp "$base/bgcolor.txt"				www/images/bgcolor.txt
			cp "$base/font_face.txt"			www/images/font_face.txt
			cp "$base/font_color.txt"			www/images/font_color.txt
		;;
		xoai)
			base="$bw/kunden/hotel_xoai_vietnam/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/button_login.gif"			www/images/button_login_de.gif
			cp "$base/logo.gif"				www/images/logo.gif
			cp "$base/bgcolor.txt"				www/images/bgcolor.txt
			cp "$base/font_face.txt"			www/images/font_face.txt
			cp "$base/font_color.txt"			www/images/font_color.txt
		;;
		ibfleesensee)
			base="$bw/kunden/tui-iberotel_fleesensee/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/button_login_de.gif"			www/images/button_login_de.gif
			cp "$base/logo.gif"				www/images/logo.gif
			cp "$base/bgcolor.txt"				www/images/bgcolor.txt
			cp "$base/font_face.txt"			www/images/font_face.txt
			cp "$base/font_color.txt"			www/images/font_color.txt
		;;
		dhfleesensee)
			base="$bw/kunden/Dorfhotel Fleesensee/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/button_login_de.gif"			www/images/button_login_de.gif
			cp "$base/logo_dorfhotel_fleesensee.gif"	www/images/logo.gif
			cp "$base/bgcolor.txt"				www/images/bgcolor.txt
			cp "$base/font_face.txt"			www/images/font_face.txt
			cp "$base/font_color.txt"			www/images/font_color.txt
		;;
		fparkssee)
			base="$bw/kunden/ferienpark_scharmuetzelsee/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/loginbutton.gif"			www/images/button_login_de.gif
			cp "$base/logo.gif"				www/images/logo.gif
			cp "$base/bgcolor.txt"				www/images/bgcolor.txt
		;;
		olympia)
			base="$bw/kunden/cans-niko_jovicevic/Hotel-Olympia_Muenchen/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/button_login_de.gif"		www/images/button_login_de.gif
			cp "$base/olympia-crop.gif"		www/images/logo2.gif
			cp "$base/balken.gif"			www/images/logo.gif
			cp "$base/bgcolor.txt"			www/images/bgcolor.txt
			cp "$base/font_face.txt"		www/images/font_face.txt
			cp "$base/font_color.txt"		www/images/font_color.txt
		;;
		spbansin)
			base="$bw/Akquise/Angebote_Ferienparks/Bansin/Seepark Bansin/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/button_login_de.gif"						www/images/button_login_de.gif
			cp "$base/logo_seepark_bansin_crop_190px_alpha.gif"			www/images/logo.gif
			cp "$base/font_face.txt"						www/images/font_face.txt
			cp "$base/font_color.txt"						www/images/font_color.txt
		;;
		itzehoe)
			base="$bw/kunden/stadtwerke_itzehoe/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/loginbutton_orangerot.gif					www/images/button_login_de.gif
			cp $base/einzellogo_01_crop_16cols.gif					www/images/logo.gif
			cp $base/font_face.txt							www/images/font_face.txt
			cp $base/font_color.txt							www/images/font_color.txt
		;;
		tkolleg)
			base="$bw/kunden/Thueringenkolleg/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/loginbutton.gif						www/images/button_login_de.gif
			cp $base/tkolleg-merged-cropped.gif					www/images/logo.gif
			cp $base/bgcolor.txt							www/images/bgcolor.txt
			cp $base/font_face.txt							www/images/font_face.txt
			cp $base/font_color.txt							www/images/font_color.txt
		;;
		hotello-*)
			case "$network" in
				*K80)
					base="$bw/kunden/cans-niko_jovicevic/Hotello_K80-WLAN-System/grafiken/weblogin"
				;;
				*B01)
					base="$bw/kunden/cans-niko_jovicevic/Hotello_B01-WLAN-System/grafiken/weblogin"
				;;
				*F22)
					base="$bw/kunden/cans-niko_jovicevic/Hotello_F22-WLAN-System/grafiken/weblogin"
				;;
				*H09)
					base="$bw/kunden/cans-niko_jovicevic/Hotello_H09-WLAN-System/grafiken/weblogin"
				;;
				*)
					base="$bw/kunden/cans-niko_jovicevic/Hotello_H09-WLAN-System/grafiken/weblogin"
				;;
			esac

			copy_essentials "$base"

			cp $base/button_login_de2_grau.gif					www/images/button_login_de.gif
			cp $base/Logo_Hotello_Gruppe_Blau_negativ_PANTONE_crop_251px.gif	www/images/logo.gif
			cp $base/bgcolor-dunkelblau.txt						www/images/bgcolor.txt
			cp $base/font_face.txt							www/images/font_face.txt
			cp $base/font_color.txt							www/images/font_color.txt
		;;
		limona)
			base="$bw/kunden/limona_weimar/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/loginbutton.gif						www/images/button_login_de.gif
			cp $base/logo_16cols.gif						www/images/logo.gif
#			cp $BASE/font_face.txt							www/images/font_face.txt
#			cp $BASE/font_color.txt							www/images/font_color.txt
		;;
		shankar)
			base="$bw/kunden/shankar_peerthy/africa/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/adtag.js							www/advertisement.js
			cp $base/button_login_de.gif						www/images/button_login_de.gif
			cp $base/WiCloud_switzerlang_16cols.gif					www/images/logo.gif
			cp $base/font_face.txt							www/images/font_face.txt
			cp $base/font_color.txt							www/images/font_color.txt
		;;
		cupandcoffee)
			base="$bw/kunden/cup_und_coffee/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/loginbutton.gif						www/images/button_login_de.gif
			cp $base/coffee_small.gif						www/images/logo.gif
			cp $base/font_face.txt							www/images/font_face.txt
			cp $base/font_color.txt							www/images/font_color.txt
		;;
		preskil)
			base="$bw/kunden/shankar_peerthy/mauritius/preskil/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/loginbutton_orangerot.gif					www/images/button_login_de.gif
			cp $base/logo.gif							www/images/logo.gif
			cp $base/logo3.gif							www/images/logo3.gif
			cp $base/font_face.txt							www/images/font_face.txt
			cp $base/font_color.txt							www/images/font_color.txt
		;;
		satama)
			base="$bw/kunden/SATAMA/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/loginbutton.gif					www/images/button_login_de.gif
			cp $base/satama-logo_crop_217px.gif				www/images/logo.gif
			cp $base/bgcolor.txt						www/images/bgcolor.txt
		;;
		castelfalfi)
			base="$bw/kunden/castelfalfi/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/button_login_de.gif	www/images/
			cp $base/logo.gif		www/images/logo.gif
			cp "$base/bgcolor.txt"		www/images/bgcolor.txt
			cp "$base/font_face.txt"	www/images/font_face.txt
			cp "$base/font_color.txt"	www/images/font_color.txt
		;;
		marinabh)
			base="$bw/kunden/marina-boltenhagen/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/button_login_de.gif	www/images/
			cp $base/logo.gif		www/images/logo.gif
			cp "$base/bgcolor.txt"		www/images/bgcolor.txt
			cp "$base/font_face.txt"	www/images/font_face.txt
			cp "$base/font_color.txt"	www/images/font_color.txt
		;;
		boltenhagendh)
			base="$bw/kunden/tui-boltenhagen/dorfhotel/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/button_login_de.gif	www/images/
			cp $base/logo.gif		www/images/logo.gif
			cp "$base/bgcolor.txt"		www/images/bgcolor.txt
			cp "$base/font_face.txt"	www/images/font_face.txt
			cp "$base/font_color.txt"	www/images/font_color.txt
		;;
		giancarlo)
			base="$bw/kunden/Giancarlo/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/button_login_de.gif	www/images/
			cp $base/logo.gif		www/images/logo.gif
			cp "$base/bgcolor.txt"		www/images/bgcolor.txt
			cp "$base/font_face.txt"	www/images/font_face.txt
			cp "$base/font_color.txt"	www/images/font_color.txt
		;;
		palais)
			base="$bw/kunden/palais_altstadt/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/button_login_de.gif	www/images/
			cp $base/logo.gif		www/images/logo.gif
			cp "$base/bgcolor.txt"		www/images/bgcolor.txt
			cp "$base/font_face.txt"	www/images/font_face.txt
			cp "$base/font_color.txt"	www/images/font_color.txt
		;;
		malchowit)
			base="$bw/kunden/malchowit/wlan-installationen/zimmer_mellentin/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/button_login_de.gif	www/images/
			cp $base/logo.gif		www/images/logo.gif
			cp "$base/bgcolor.txt"		www/images/bgcolor.txt
			cp "$base/font_face.txt"	www/images/font_face.txt
			cp "$base/font_color.txt"	www/images/font_color.txt
		;;
		leonardo)
			base="$bw/kunden/Leonardo_Leipzig/grafiken/weblogin"
			copy_essentials "$base"

			cp $base/button_login_de.gif			www/images/
			cp $base/logo_leonardo_Symbol_16cols.gif	www/images/logo.gif
		;;
		lisztwe)
			base="$bw/kunden/Messepark Leipzig Markkleeberg/Hotel_Liszt/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/logo.gif"		www/images/logo.gif
			cp "$base/loginbutton.gif"	www/images/button_login_de.gif
			cp "$base/landing_page.txt"	www/images/
		;;
		adagio)
			base="$bw/kunden/Messepark Leipzig Markkleeberg/Hotel_Adagio/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/logo.gif"		www/images/logo.gif
			cp "$base/loginbutton.gif"	www/images/button_login_de.gif
			cp "$base/landing_page.txt"	www/images
			cp "$base/bgcolor.txt"		www/images
		;;
		berlinle)
			base="$bw/kunden/hotel_berlin_in_leipzig/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/logo.gif"		www/images/logo.gif
			cp "$base/loginbutton.gif"	www/images/button_login_de.gif
			cp "$base/landing_page.txt"	www/images
			cp "$base/bgcolor.txt"		www/images
		;;
		marinapark)
			base="$bw/kunden/dancenter_marinapark/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/DanCenter-Logo_GIF_transparent_crop_220px_8cols.GIF"	www/images/logo.gif
			cp "$base/loginbutton.gif"					www/images/button_login_de.gif
			cp "$base/landing_page.txt"					www/images
			cp "$base/bgcolor.txt"						www/images
		;;
		vivaldi)
			base="$bw/kunden/vivaldi hotel/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/logo_alt.gif"					www/images/logo.gif
#			cp "$BASE/logo-vivaldi_hotel_leipzig_optimized.gif"	www/images/logo.gif
			cp "$base/loginbutton.gif"				www/images/button_login_de.gif
			cp "$base/landing_page.txt"				www/images
			cp "$base/bgcolor.txt"					www/images
		;;
		apphalle)
			base="$bw/kunden/Messepark Leipzig Markkleeberg/AppartementhausHalle/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/logo.gif"		www/images/logo.gif
			cp "$base/loginbutton.gif"	www/images/button_login_de.gif
			cp "$base/landing_page.txt"	www/images/
		;;
		sachsenhausen)
			base="$bw/kunden/elektro-schaefer/breitband_sachsenhausen/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/logo.gif"				www/images/logo.gif
			cp "$base/loginbutton.gif"			www/images/button_login_de.gif
			cp "$base/landing_page.txt"			www/images/
			cp "$base/rules_meta_de.txt"			www/images/weblogin_rules_de_meta
			cp "$base/rules_meta_en.txt"			www/images/weblogin_rules_en_meta
			cp "$base/rules_meta_fr.txt"			www/images/weblogin_rules_fr_meta

			cp "$bw/vorlagen/nutzungsbedingungen/nutzungsbedingungen_deutsch-ISO_8859-1.txt"	www/images/weblogin_rules_de.txt
			cp "$bw/vorlagen/nutzungsbedingungen/nutzungsbedingungen_english-ISO_8859-1.txt"	www/images/weblogin_rules_en.txt
			cp "$bw/vorlagen/nutzungsbedingungen/nutzungsbedingungen_france-ISO_8859-15.txt"	www/images/weblogin_rules_fr.txt
		;;
		paltstadt)
			base="$bw/kunden/Elektro-Steinmetz/Pension_Altstadt/weblogin"
			copy_essentials "$base"

			cp "$base/logo.gif"			www/images/logo.gif
			cp "$base/loginbutton.gif"		www/images/button_login_de.gif
			cp "$base/bgcolor.txt"			www/images/
		;;
		liszt28)
##			BASE="$BW/kunden/liszt28/weblogin"
#			BASE="$BW/kunden/liszt28/weblogin/lalaba"
#			BASE="$BW/kunden/liszt28/weblogin/barcamp2012"
			base="$bw/kunden/liszt28/weblogin/schlachthof"
			copy_essentials "$base"

#			wget -O www/images/logo.gif http://heartbeat.piratenfreifunk.de/images/logos_merged.png
#			cp "$BASE/foto-liszt28-vorderansicht.gif"	www/images/logo.gif
##			cp "$BASE/franz_liszt-partitur.gif"		www/images/logo.gif
##			cp "$BASE/button_login_de.gif"			www/images/button_login_de.gif
##			cp "$BASE/landing_page.txt"			www/images/
##			cp "$BASE/bgcolor.txt"				www/images/
#			echo "http://google.de/search?q=piraten+freifunk" >www/images/landing_page.txt

#			cp "$BASE/background_body_crop_400px.gif"	www/images/logo.gif
			cp "$base/image-schlacht001-schrift-440px-16cols.gif"	www/images/logo.gif	|| die
#			cp "$BASE/logo.gif"				www/images/logo.gif
			cp "$base/loginbutton.gif"			www/images/button_login_de.gif	|| die
			cp "$base/bgcolor.txt"				www/images/			|| die
#			cp "$BASE/landing_page.txt"			www/images/
#			cp "$BASE/font_face.txt"			www/images/
#			cp "$BASE/font_color.txt"			www/images/
		;;
		monami)
			base="$bw/kunden/monami/grafiken/weblogin"
			copy_essentials "$base"

			cp "$base/monami-haus-64col.gif"	www/images/logo.gif
			cp "$base/button_login_de.gif"		www/images/button_login_de.gif
			cp "$base/landing_page.txt"		www/images/
		;;
		ffweimar)
			base="$bw/kunden/weimarnetz/grafiken/weblogin"
			copy_essentials "$base"

#			cp "$BASE/weimarnetz-mittelalter.jpg"			www/images/intro.jpg
			cp "$base/schaeuble/head.gif"				www/
			cp "$base/schaeuble/watching.js"			www/
#			cp "$BASE/logocontest-itten-brahm17-transparent.gif"	www/images/logo.gif			# really?
			cp "$base/ulis_logo.gif"				www/images/logo.gif
			cp "$base/button_login_de.gif"				www/images/button_login_de.gif		# really?


			# http://wireless.subsignal.org/index.php?title=Bild:Falke16.jpg
			# http://wireless.subsignal.org/images/d/d4/Die_suche_klein.JPG
			# http://wireless.subsignal.org/images/c/c7/Freifunkwiese_klein.jpg
			# http://wireless.subsignal.org/images/b/b6/Social_event.jpg
			# http://weimarnetz.de/freifunk/bilder/wirelessafrica.jpg
			# http://weimarnetz.de/freifunk/bilder/Node354_klein_schrift.jpg
		;;
	esac

	chmod -R 777 www	# rw-r-r

	ls -lR www/

	[ -e www/cgi-bin/userdata.txt ] && {
		echo
		echo "Userdata:"
		cat www/cgi-bin/userdata.txt
	}

	[ -e www/images/landing_page.txt ] && {
		echo
		echo "Landing Page: '$( cat www/images/landing_page.txt )'"
	}

	echo
	find www/ -type f | while read -r myfile; do {
		file -i "$myfile" | grep -q ': image/' && {
			echo "$( file -b "$myfile" )	$myfile"
		}
	} done
	echo

	[ -e 'www/images/button_login_de.gif' ] || {
		echo
		echo "ERROR - not found: www/images/button_login_de.gif"
		echo
	}

        tar --owner=root --group=root -cvzf control.tar.gz ./control
	tar --owner=root --group=root -cvzf data.tar.gz $( test -d www && echo www ) $( test -d etc && echo etc )
	tar --owner=root --group=root -cvzf $FILE ./debian-binary ./control.tar.gz ./data.tar.gz

	cd ..
	rm -fR "$working_dir"
	ls -l "$file"
}

ACTION="$1"
NETWORK="$2"
VERSION="$3"

case "$ACTION" in
	'adblock')
		build_package_adblock "$NETWORK" "$VERSION"
	;;
	'mysettings')
		build_package_mysettings "$NETWORK" "$VERSION"
	;;
	'mydesign')
		[ "$VERSION" = '?' ] && {
			wget -qO - "http://intercity-vpn.de/networks/$2/packages/Packages" | while read -r LINE; do {
				case "$LINE" in
					*'mydesign'*) DIRTY=1 ;;
				esac

				case "$DIRTY" in
					1)
						case "$LINE" in
							'Version'*)
								echo "$LINE"
								exit 1
							;;
						esac
					;;
				esac
			} done

			exit 1
		}

		build_package_mydesign "$NETWORK" "$VERSION"
	;;
esac
