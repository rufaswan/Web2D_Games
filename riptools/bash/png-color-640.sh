#!/bin/bash
[ $(which convert ) ] || exit
[ $(which identify) ] || exit
renice   --priority 19  --pid $$
taskset  --pid  --cpu-list 0  $$

DIR_640=''
DIR_WORK=$(mktemp -d)

# color640  6  PNG  for dir/file
# color640  8  PNG  for file
# $1  bpp
# $2  realpath in
function color640 {
	[ -f "$2" ] || return

	local format=$(identify  -format "%w %h %k"  "$2")
	[ "$format" ] || return

	local base=$(basename "$2")
	local width  height  color
	read -r  width  height  color  <<< "$format"

	# manga are portrait only
	if (( $width < $height )); then
		local bpp=1
		(( $1 == 6 )) && bpp=63
		(( $1 == 8 )) && bpp=255

		# linear RGB (gamma = 1.0)
		# standard non-linear sRGB (gamma ≈ 2.2)
		convert  -quiet      \
			"$2"             \
			-alpha      off  \
			-resize     640x640\^ \
			-colorspace sRGB \
			+dither          \
			-colors     $bpp \
			-interlace  none \
			-strip           \
			-define png:include-chunk=none   \
			-define png:compression-filter=0 \
			-define png:compression-level=9  \
			"$DIR_640"/"$base".png
	else
		# You can use "-extract" as alternative to 'file[size]',
		# but the extract option must be before the input image.
		convert  -quiet    \
			"$2"           \
			+repage        \
			-format png    \
			-crop   50%x100% \
			+repage        \
			"$DIR_WORK"/tmp-%d.png

		# break landscape image into into portrait
		# manga are right to left (21) order
		mv -f "$DIR_WORK"/tmp-0.png   "$DIR_WORK"/"$base"-b.png
		mv -f "$DIR_WORK"/tmp-1.png   "$DIR_WORK"/"$base"-a.png
		color640  $1  "$DIR_WORK"/"$base"-a.png
		color640  $1  "$DIR_WORK"/"$base"-b.png
	fi
}

while [ "$1" ]; do
	t1="$(realpath "$1")"
	shift

	if [ -f "$t1" ]; then
		DIR_640='.'
		color640  8  "$t1"
	fi

	if [ -d "$t1" ]; then
		echo "[$#] $t1"

		DIR_640="$t1-64"
		mkdir -p "$DIR_640"

		for img in "$t1"/*.*; do
			color640  6  "$img"
			echo -n .
		done

		echo "done"
	fi
done

# clean up + free space
if [ -d "$DIR_WORK" ]; then
	rm -f  "$DIR_WORK"/*.png
	rmdir  "$DIR_WORK"
fi

<<'////'
| Feature | Linear RGB | Non-Linear sRGB |
|---|---|---|
| Scale | Proportional to physical light | Curved for human eye sensitivity |
| Middle Gray (50% value) | 50% physical brightness | ~21.4% physical brightness |
| Shadow detail (8-bit) | Poor (causes color banding) | High (smooth dark gradients) |
| Primary Use | Resizing, blurring, 3D rendering | Screens, web browsers, JPEG/PNG files |
////
