#!/bin/bash
[ $(which convert ) ] || exit
[ $(which identify) ] || exit
renice   --priority 19  --pid $$
taskset  --pid  --cpu-list 0  $$

DIR_640=''
DIR_WORK=$(mktemp -d)

# $1  realpath
function manga640 {
	[ -f "$1" ] || return

	local format=$(identify  -format "%w %h %k"  "$1")
	[ "$format" ] || return

	local base=$(basename "$1")
	local width  height  color
	read -r  width  height  color  <<< "$format"

	# manga are portrait only
	local clr  bpp
	if (( $width < $height )); then
		if (( $color > 99999 )); then
			# full color page , 6-bpp
			clr='sRGB'
			bpp=63
		else
			# b&w or mono color page , 3-bpp
			clr='Gray'
			bpp=7
		fi

		# -alpha  before -resize = prevent transparent pixel bleeding
		# +dither before -colors = turn OFF dither before reduce color
		convert  -quiet      \
			"$1"             \
			-alpha      off  \
			-resize     640x640\^ \
			-colorspace $clr \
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
			"$1"           \
			+repage        \
			-format png    \
			-crop   50%x100% \
			+repage        \
			"$DIR_WORK"/tmp-%d.png

		# break landscape image into into portrait
		# manga are right to left (21) order
		mv -f "$DIR_WORK"/tmp-0.png   "$DIR_WORK"/"$base"-b.png
		mv -f "$DIR_WORK"/tmp-1.png   "$DIR_WORK"/"$base"-a.png
		manga640  "$DIR_WORK"/"$base"-a.png
		manga640  "$DIR_WORK"/"$base"-b.png
	fi
}

while [ "$1" ]; do
	t1="$(realpath "$1")"
	shift

	[ -d "$t1" ] || continue
	echo "[$#] $t1"

	DIR_640="$t1-64"
	mkdir -p "$DIR_640"

	for img in "$t1"/*.*; do
		manga640  "$img"
		echo -n .
	done

	echo "done"
done

# clean up + free space
if [ -d "$DIR_WORK" ]; then
	rm -f  "$DIR_WORK"/*.png
	rmdir  "$DIR_WORK"
fi

<<'////'
original  1058x1500  62,520,331
resized    903x1280  48,665,380 (77.8%)

http://www.imagemagick.org/script/command-line-processing.php#geometry
	widthxheight    Maximum values of width and height given, aspect ratio preserved.
	widthxheight\^  Minimum values of width and height given, aspect ratio preserved.
	widthxheight\!  Width and height emphatically given, original aspect ratio ignored.
	widthxheight\>  Shrinks  an image with dimension(s) larger  than the corresponding width and/or height argument(s).
	widthxheight\<  Enlarges an image with dimension(s) smaller than the corresponding width and/or height argument(s).

	image = 400x400
	300x200   -> 200x200
	300x200\^ -> 300x300
	300x200\! -> 300x200 , exact
	300x200\> -> 200x200 ,  larger=shrink
	300x200\< -> 400x400 , smaller=no change


For most image processing tasks, arrange your operators between IN and OUT in this logical sequence:

| Stage | What to do | Common Options | Why it goes here |
|---|---|---|---|
| 1. Geometry / Framing | Crop, trim, or rotate first | -crop, -trim, -rotate, -auto-orient | Removes unwanted edges before resizing or calculating color adjustments. |
| 2. Tonal & Color Edits | Fix brightness, contrast, or color balance | -normalize, -level, -modulate, -colorspace | Works best on full-resolution data before shrinking discards detail. |
| 3. Resizing | Scale to final dimensions | -resize, -thumbnail, -scale | Shrinking interpolates pixels; doing this after cropping and color fixes gives cleaner results. |
| 4. Sharpening | Restore crispness lost during resize | -sharpen, -unsharp | Resizing slightly blurs edges, so sharpening right after brings detail back. |
| 5. Color Reduction & Metadata | Limit palette and strip junk | +dither, -colors, -strip | Must happen last so earlier steps (like resizing or sharpening) don't re-introduce thousands of blended colors. |
| 6. Output Encoding | Set compression before writing | -quality, -define png:... | Configures how the final pixels are packed into OUT. |


* +dither before -colors "$bpp": In your original script, -colors runs with ImageMagick's default Floyd-Steinberg dithering enabled, and +dither arrives too late to do anything. Moving +dither right before -colors disables dithering and noticeably shrinks PNG file sizes.
* -alpha off before -resize: Turning off transparency first prevents -resize from blending transparent edge pixels (which often carry hidden black RGB values) into your visible colors, avoiding dark halos around edges.
* -strip and -interlace none at the end: Both are output/metadata settings, so grouping them right before "$1".png keeps the pipeline tidy (and -interlace none is already the default for PNGs, though keeping it explicit is harmless).

////
