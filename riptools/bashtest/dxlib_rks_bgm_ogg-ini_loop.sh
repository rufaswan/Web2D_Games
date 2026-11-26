#!/bin/bash
[ $(which ffprobe) ] || exit

while [ "$1" ]; do
	t1=$(realpath "$1")
	shift
	[ -f "$t1" ] || continue

	tit="${t1%.*}"
	[ -f "$tit.ini" ] || continue

	msec=$(<"$tit.ini")
	(( $(bc <<< "$msec < 1000") )) && continue

	sec=$(bc -l <<< "scale=6; $msec / 1000")
	dur=$(ffprobe -v 0 \
		-select_streams  a:0     \
		-print_format    csv=p=0 \
		-show_entries    stream=duration \
		"$t1"
	)
	[ "$dur" ] || continue

	echo -n > "$t1".loop
	printf "LOOP_START=$sec\r\n" >> "$t1".loop
	printf "LOOP_END=$dur\r\n"   >> "$t1".loop
done

