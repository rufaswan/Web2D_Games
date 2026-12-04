#!/bin/bash
[ $(which convert) ] || exit
renice   --priority 19  --pid $$
taskset  --pid  --cpu-list 0  $$

usage="
usage: ${0##*/}  [bpp]  IMG_FILE...
bpp:
  1  to   2 colors palette PNG
  2  to   4 colors palette PNG
  3  to   8 colors palette PNG
  4  to  16 colors palette PNG
  5  to  32 colors palette PNG
  6  to  64 colors palette PNG
  7  to 128 colors palette PNG
  8  to 256 colors palette PNG [default]
"

[ $# = 0 ] && { echo "$usage"; exit; }

color=255
resize=''
while [ "$1" ]; do
	t1="${1%/}"
	#tit="${t1%.*}"
	#ext="${t1##*.}"
	shift

	if [ -f "$t1" ]; then
		grep=$(grep \^[0-9a-zA-Z] <<< "$t1")
		[ "$grep" ] || t1=./"$t1"

		mime=$(file  --brief  --mime-type  "$t1" | grep 'image/')
		[ "$mime" ] || continue

		echo "[$#] $t1"
		convert  -quiet       \
			"$t1"             \
			$resize           \
			+dither           \
			-colors    $color \
			-interlace none   \
			-strip            \
			-define png:include-chunk=none,trns \
			-define png:compression-filter=0    \
			-define png:compression-level=9     \
			"$t1".png

		touch  --reference="$t1"  "$t1".png
	else
		grep=$(grep [0-9]x[0-9] <<< "$t1")
		if [ "$grep" ]; then
			resize="-resize $grep"
		else
			# bKGD (background color chunk) = +1 color
			case "$t1" in
				'1')  color=1;;
				'2')  color=3;;
				'3')  color=7;;
				'4')  color=15;;
				'5')  color=31;;
				'6')  color=63;;
				'7')  color=127;;
				*)    color=255;;
			esac
		fi
	fi
done

<<'////'
http://www.libpng.org/pub/png/book/chapter09.html
	The first rule is that filters are rarely useful on palette images,
	so don't even bother with them.

	Filters are also rarely useful on low-bit-depth (grayscale) images,
	although there have been rare cases in which promoting such an image to 8 bits and then filtering has been effective.
	In general, however, filter type None is best.

identify -format '%A'  $img
identify -format '%[opaque]'  $img
convert $img -channel A -threshold 0    $img
convert $img -channel A -threshold 254  $img
convert $img -channel A -threshold 1%   $img
convert $img -channel A -threshold 99%  $img
convert $img -channel A -separate       $img-alpha

Galzoo GA (2265 png)
	8bit 118,625,999
	7bit  95,568,905 (+19.43%)
	6bit  74,115,932 (+37.52%)
	5bit  59,546,019 (+49.80%)
	4bit  44,597,554 (+62.40%)
	3bit (+%)
	2bit (+%)
	1bit (+%)

JPG to PNG
	7-bpp PNG > JPG > 6-bpp PNG
	colored  6-bpp
	gray     3-bpp
////
