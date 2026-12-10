#!/bin/bash
[ $(which ffprobe) ] || exit
[ $(which oggenc ) ] || exit
renice   --priority 19  --pid $$
taskset  --pid  --cpu-list 0  $$

echo "@usage : ${0##*/}  VIDEO_FILE..."
[ $# = 0 ] && exit
[ -t 0 ] && xt='' || xt='xterm -e'

MAX_10_GIF=$(( 1000 * 1000 * 2))
MAX_16_GIF=$(( 1024 * 1024 * 2))
TMP_GIF=/tmp/$$.gif

# $1  fname
function optgif {
	# actively optimize until resulf GIF is under 2 MB"
	local scale=640
	while [ TRUE ]; do
		echo "scale = $scale"
		# 640x640\<  only shrinks larger than 640x640
		# 640x640\^  shorter side is 640
		ffmpeg -y    \
			-v  0    \
			-i  "$1" \
			-vf "scale=\
					'if(gt(iw,ih),-2,if(gt(iw,$scale),$scale,-2))'\
					:'if(gt(ih,iw),-2,if(gt(ih,$scale),$scale,-2))',\
				fps=10,\
				split[v0][v1];\
				[v0]palettegen=\
					stats_mode=full\
					:max_colors=15\
					:reserve_transparent=1\
					:transparency_color=magenta[p];\
				[v1][p]paletteuse=\
					dither=none\
					:diff_mode=rectangle" \
			-map_metadata -1 \
			-map_chapters -1 \
			-fflags +bitexact -bitexact \
			$TMP_GIF

		local diff=$(( $MAX_16_GIF - $(stat -c%s $TMP_GIF) ))
		if (( $diff < 0 )); then
			echo "[$diff] result larger than original"

			# scale  640 600 560 520 480 440 400 360 320 280 240 200 160 120 80 40 0
			(( scale -= 40 ))
			(( $scale < 144 )) && return
		else
			echo "[$diff] done"
			mv -vf  $TMP_GIF  "$1".gif
			touch  --reference="$1"  "$1".gif
			return
		fi
	done
}

ffprobe=(
	ffprobe
	-count_packets
	-loglevel        quiet
	-select_streams  v:0
	-show_entries    stream=nb_read_packets
	-print_format    default=nokey=1:noprint_wrappers=1
)

while [ "$1" ]; do
	t1="$1"
	shift

	[ -f "$t1" ] || continue

	# check if has video stream
	t1=$(realpath "$t1")
	cnt=$(${ffprobe[@]}  "$t1")
	[ "$cnt" ] || continue
	(( $cnt > 1 )) || continue

	echo "[$#][$cnt] $t1"
	optgif  "$t1"
done

<<'////'

////
