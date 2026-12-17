#!/bin/bash
renice   --priority 19  --pid $$
taskset  --pid  --cpu-list 0  $$
########################################
# !! This script is for 32-bit only !!
#
# https://forum.winehq.org/viewtopic.php?t=24127
# 32-bit prefixes are for 32-bit programs and should only be used with 32-bit wine.
# 64-bit prefixes are for 64-bit programs and should only be used with 64-bit wine.
#
# /bin/wine   = for 32-bit EXE + DLL only
# /bin/wine64 = for 64-bit EXE + DLL only
#
# https://gitlab.winehq.org/wine/wine/-/releases/wine-11.0
# wine 11.0 = new WoW64 architecture
#   /bin/wine is 64-bit and can run both 64-bit and 32-bit EXE + DLL
#   dropped  WINEARCH='win32'
#   dropped  /bin/wine64
########################################
# $@  message
function w32_exit {
	echo "$@"
	exit
}
# $1  lang
function w32_langloc {
	local sjis="/usr/share/i18n/charmaps/$1.gz"
	if [ -f "$sjis" ]; then
		mkdir -p "$HOME/sjisdef"
		# -c  --force
		# -f  --charmap=FILE
		# -i  --inputfile=FILE
		localedef             \
			--force           \
			--charmap=$1      \
			--inputfile=ja_JP \
			"$HOME/sjisdef/ja_JP.$1"
		export LOCPATH="$HOME/sjisdef"
		export    LANG="ja_JP.$1"
	else
		echo "NOT FOUND : $sjis"
		echo "REQUIRED  : locales_\*_all.deb"
	fi
}
########################################
FILE_BIN="$(which file) --dereference  --brief"
WINE_BIN="$(which wine)"
if [ -z "$($FILE_BIN  "$WINE_BIN" | grep 'ELF 32-bit LSB exe')" ]; then
	w32_exit "wine (32-bit) no found"
fi

# look for 32-bit LIB for WINE
export    LD_LIBRARY_PATH=$HOME/opt/lib32:/usr/lib32:/lib32:"$PWD"
export LIBGL_DRIVERS_PATH=/usr/lib/i386-linux-gnu/dri:/usr/lib32/dri:/lib32/dri:"$PWD"

# wiki.winehq.org/Debug_Channels
#export WINEDEBUG='err+all,warn-all,fixme-all,trace-all'
#export WINEDEBUG='-all,err+all'
export WINEDEBUG='-all,err+module'

# wiki.winehq.org/Wine_User%27s_Guide#DLL_Overrides
dll=(
	winemenubuilder.exe=d
	mshtml=d    # Disable Gecko
	mscoree=d   # Disable Mono
	quartz=d    # MPEG-1 system streams
	dsound=n,b  # Touhou Vorbis DLL

	# disable check/download updates
	#ws2_32=d    # Winsock 2 (TCP/IP network sockets)
	#wininet=d   # High-level HTTP and FTP protocol handling
	#winhttp=d   # Non-interactive server/service HTTP requestst
)
#export WINEDLLOVERRIDES=$(tr ' ' \; <<< "${dll[*]}")
export WINEDLLOVERRIDES=$(IFS=\;; echo "${dll[*]}")

# wiki.winehq.org/FAQ
export   WINEARCH='win32'
export       HOME="/tmp/$WINEARCH-home"
export WINEPREFIX="$HOME/prefix"
########################################
if [ ! -d "$WINEPREFIX" ]; then
	echo "New HOME = $HOME"
	mkdir    -p $WINEPREFIX
	$WINE_BIN wineboot --init
	$WINE_BIN winecfg  -v winxp
fi

if [ $# = 0 ]; then
	echo "            HOME : $HOME"
	echo "       WINEDEBUG : $WINEDEBUG"
	echo "WINEDLLOVERRIDES : $WINEDLLOVERRIDES"
	$WINE_BIN winecfg
	$WINE_BIN wineserver -k
	win32_exit
fi
########################################
# $1  wxh = 640x480
function w32_desk {
	local id=$(date +%s)
	local res  w  h
	if [ "$1" ]; then
		res="$1"
	else
		res=$(xrandr --current | awk '/\*/ {print $1; exit}')
		w=$(( ${res%x*} * 75 / 100 ))
		h=$(( ${res#*x} * 75 / 100 ))
		res="${w}x${h}"
	fi
	echo "explorer /desktop=$WINEARCH-$id,$res"
}
function w32_appdata {
	[ "$USER" ] || w32_exit "no USER"
	local c="$WINEPREFIX/drive_c"
	local u="$c/users/$USER"

	# Link modern AppData (Roaming, Local, LocalLow)
	for dir in "$u/AppData/"*; do
		[ -d "$dir" ] && ln -sfn "$dir" "$HOME/AppData_$(basename "$dir")"
	done

	# Link Windows XP style Application Data
	if [ -d "$u/Application Data" ]; then
		ln -sfn "$u/Application Data" "$HOME/XP_AppData"
	fi

	# Link All Users / ProgramData (where many old games store shared configs)
	if [ -d "$c/ProgramData" ]; then
		ln -sfn "$c/ProgramData" "$HOME/ProgramData"
	fi
}
function w32_mouselock {
	echo 'Mouse Lock'
	# reg.exe  add  "HKCU\\Software\\Wine\\DirectInput"
	# /v (Value Name)
	# /t (Data Type )  /d (Data)
	# /t REG_SZ        /d "force"        = "Value"="force"
	# /t REG_BINARY    /d 01020a0f       = "Value"=hex:01,02,0a,0f
	# /t REG_DWORD     /d int32          = "Value"=dword:00000001
	# /t REG_QWORD     /d int64          = "Value"=hex(b):00,04,00,00,00,00,00,00
	# /t REG_MULTI_SZ  /d "Item1\0Item2" = "Value"=hex(7):49,00,74,00...
	# /t REG_EXPAND_SZ /d "%SystemRoot%" = "Value"=hex(2):25,00,53,00...
	# /f (Force)
	$WINE_BIN  reg  add  "HKEY_CURRENT_USER\\Software\\Wine\\DirectInput" \
		/v MouseWarpOverride \
		/t REG_SZ  /d force  \
		/f
<<'////'
	local reg="$HOME/mouselock.reg"
	cat << _REG  > "$reg"
REGEDIT4

[HKEY_CURRENT_USER\\Software\\Wine\\DirectInput]
"MouseWarpOverride"="force"

_REG
	$WINE_BIN regedit  "$reg"
////
}
########################################
w32_appdata

# virtual desktop setting
desk=$(w32_desk)

# is gdb debug
winedbg=''

WINE_CMD=( $WINE_BIN )
while [ "$1" ]; do
	t1="${1%/}"
	shift

	[ -d "$t1" ] && w32_exit  "unexpected DIR"

	if [ -f "$t1" ]; then
		tit="${t1%.*}"
		ext=$(tr '[A-Z]' '[a-z]' <<< "${t1##*.}")

		case $ext in
			exe)
				type=$($FILE_BIN  "$t1")
				case "$type" in
					'PE32 executable (GUI)'*)
						WINE_CMD+=($winedbg  $desk  "$t1")
						;;
					'PE32 executable (console)'*)
						WINE_CMD+=($winedbg  cmd /c  "$t1")
						;;
					*)  w32_exit  "type = $type";;
				esac
				;;
			bat)  w32_exit  $($WINE_BIN cmd /c   "$t1");;
			reg)  w32_exit  $($WINE_BIN regedit  "$t1");;
			msi)  w32_exit  $($WINE_BIN msiexec /i  "$t1");;
			*)    w32_exit  "ext = $ext";;
		esac
		break
	else
		# --options

		# update virtual desktop size
		if [ $(grep [0-9]x[0-9] <<< "$t1") ]; then
			desk=$(w32_desk  "$t1")
			continue
		fi

		# left-trim -
		# ${1%%[^-]*} : Strips everything from the first non-- character (d) to the end of the string, leaving just the leading hyphens: "--"
		# ${1#"--"}   : Strips that exact "--" prefix from the left side of $1
		t1=${t1#"${t1%%[^-]*}"}

		# parse options
		case "$t1" in
			'k' | 'kill')   w32_exit  $($WINE_BIN wineserver -k);;
			'h' | 'help')   w32_exit  $($WINE_BIN --help   );;
			'V' | 'ver' )   w32_exit  $($WINE_BIN --version);;

			# SHIFT_JIS
			# WINDOWS-31J
			# SHIFT_JISX0213
			# EUC-JP
			# EUC-JP-MS
			# EUC-JISX0213
			# UTF-8
			'jp' | 'sjis')  w32_langloc  WINDOWS-31J;;
			'eucjp'      )  w32_langloc  EUC-JP-MS;;

			'dbg'  )  winedbg='winedbg';;
			'x'    )  desk='';;

			'reg' | 'regedit')  w32_exit  $($WINE_BIN regedit);;
			'txt' | 'notepad')  w32_exit  $($WINE_BIN notepad);;
			'cfg'   )  w32_exit  $($WINE_BIN winecfg );;
			'file'  )  w32_exit  $($WINE_BIN winefile);;
			'boot'  )  w32_exit  $($WINE_BIN wineboot -h);;
			'msi'   )  w32_exit  $($WINE_BIN msiexec  /h);;

			'mouselock')   w32_mouselock;;
		esac
	fi
done

# parsing arg for EXE
while [ "$1" ]; do
	t1="${1%/}"
	shift

	# *'/'* )  winepath --windows "$1"  # /dir/file     -> Z:\\dir\\file
	# *'\\'*)  winepath --unix    "$1"  # Z:\\dir\\file -> /dir/file
	if [[ "$t1" == */* ]]; then
		WINE_CMD+=( $($WINE_BIN winepath --windows "$t1") )
	else
		WINE_CMD+=( "$t1" )
	fi
done

echo ${WINE_CMD[@]}
${WINE_CMD[@]}

<<'////'
< 20050930
0.9 - 0.9.61
1.0  https://gitlab.winehq.org/wine/wine/-/releases/wine-1.0
1.2  The main highlights are the support for 64-bit applications, and the new graphics based on the Tango standard
1.4  The main highlights are the new DIB graphics engine, a redesigned audio stack, and full support for bidirectional text and character shaping.
1.6  The main highlights are the new Mac driver, the full support for window transparency, and the new Mono package for .NET applications support.
1.8  The main highlights are the implementation of DirectWrite and Direct2D, and the new Pulse Audio driver.
2.0  The main highlights are the support for Microsoft Office 2013, and the 64-bit support on macOS.
3.0  The main highlights are:
	* Direct3D 10 and 11 support.
	* The Direct3D command stream.
	* The Android graphics driver.
	* Improved DirectWrite and Direct2D support.
4.0  The main highlights are:
	* Vulkan support.
	* Direct3D 12 support.
	* Game controllers support.
	* High-DPI support on Android.
5.0  The main highlights are:
	* Builtin modules in PE format.
	* Multi-monitor support.
	* XAudio2 reimplementation.
	* Vulkan 1.1 support.
6.0  The areas of major changes are:
	* Core modules in PE format.
	* Vulkan backend for WineD3D.
	* DirectShow and Media Foundation support.
	* Text console redesign.
7.0  The areas of major changes are:
	* Most modules converted to PE format.
	* Better theming support, with a bundled theme for a more modern look.
	* Vastly improved HID stack and joystick support.
	* New WoW64 architecture.
8.0  The main achievement is the completion of the conversion to PE format.
9.0  The main highlights are the new WoW64 architecture and the experimental Wayland driver.
10.0  The main highlights are the new ARM64EC architecture and the high-DPI scaling support.
11.0  The main highlights are the NTSYNC support and the completion of the new WoW64 architecture.
////
