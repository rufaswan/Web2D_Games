<?php
/*
[license]
Copyright (C) 2019 by Rufas Wan

This file is part of Web2D Games.
    <https://github.com/rufaswan/Web2D_Games>

Web2D Games is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

Web2D Games is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with Web2D Games.  If not, see <http://www.gnu.org/licenses/>.
[/license]
 */
declare( strict_types=1 );

require 'tool.inc';
tool::require('func-sh');

sh::which('wget');


function goto_url( array &$resp ) : string
{
	// string(42) "  Location: https://www.reddit.com/r/bash/"
	foreach ( $resp as $rv )
	{
		$p = strpos($rv, 'Location:');
		if ( $p === false )
			continue;
		$sub = substr($rv, $p+9);
		return trim($sub);
	} // foreach ( $resp as $rv )
	return '';
}

function find_goto( string &$file ) : int
{
	$cnt_goto = 0;
	while (1)
	{
		// (/goto?url=CAESagHEIkXXMOf3VRVEuehsFduefT7ZFHdNOQnPeGopyVpew9LX4EnvYt8kn02GgmZ3dN5DvcUEkyb-GnZRZWNARZuB17RCTzQwa7PSfo96E37tJPo2zBTsvIGsyiZiR2rh_crQ1u9cmfmoP2s)
		// (/goto?url=...)
		$p1 = strpos($file, '(/goto?url=');
		if ( $p1 === false )
			break;

		$p2 = strpos($file, ')', $p1+11);
		$goto = substr($file, $p1+1, $p2-$p1-1);

		// Google's /goto endpoint rejects HTTP HEAD requests (which wget --spider sends) with a 200 OK blank/fallback page,
		// whereas standard HTTP GET requests (without --spider) return the true 302 Found redirect—even without session cookies.

		// No --spider: Sends a GET request so Google processes the /goto token and returns HTTP/1.1 302 Found.
		// -S: Prints the server HTTP response headers to stderr.
		// --max-redirect=0: Stops immediately after receiving Google's 302 response so wget never wastes bandwidth connecting to Reddit, ScrapingBee, or the other 500 target sites.
		// -O /dev/null: Discards the tiny 227-byte redirect body so your directory doesn't fill up with goto?url=... files.
		// 2>&1: Redirects stderr to stdout so grep can read the headers.
		$wget = 'wget'
			. ' --random-wait'
			. ' --no-config'
			. ' --no-hsts'
			. ' --no-check-certificate'
			. ' --server-response'
			. ' --max-redirect=0'
			. ' --user-agent="Mozilla/5.0 (Linux; Android 5.1) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/90.0.4430.66 Mobile Safari/537.36"'
			. ' --output-document=/dev/null'
			. ' "https://www.google.com%s" 2>&1';
		$res = sh::exec($wget, $goto);

		$dst = goto_url($res);
		if ( empty($dst) )
			tool::error('no location', $goto);

		$file = str_replace("($goto)", "($dst)", $file);
			$cnt_goto++;

		printf('%x', $cnt_goto & 0xf);
		sleep(1);
	} // while (1)

	if ( $cnt_goto > 0 )
		tool::trace('found goto', $cnt_goto);
	return $cnt_goto;
}

function find_search( string &$file ) : int
{
	$cnt_search = 0;
	while (1)
	{
		// (https://www.google.com/search?kgmid=...&q=...)
		$p1 = strpos($file, ' (https://www.google.com/search');
		if ( $p1 === false )
			break;

		$p2 = strpos($file, ')', $p1+31);
		$search = substr($file, $p1, $p2-$p1+1);

		$file = str_replace($search, '', $file);
			$cnt_search++;
	} // while (1)

	if ( $cnt_search > 0 )
		tool::trace('found search', $cnt_search);
	return $cnt_search;
}

function markdown( string $fname ) : void
{
	$file = file_get_contents($fname);
	if ( empty($file) )  return;

	tool::trace(__FUNCTION__, $fname);
	$cnt_goto   = find_goto  ($file);
	$cnt_search = find_search($file);

	if ( $cnt_goto > 0 || $cnt_search > 0 )
		tool::save($fname.'.md', $file);
}

for ( $i=1; $i < $argc; $i++ )
	markdown( $argv[$i] );

/*
[1] (/goto?url=CAESVgHEIkXXwgefQSLOE04CX1vEphIxU63GjoJp3fLcoaP21O5hb_wOl8Rjr7YXeBRi3z9nsqyAS0ge4n2rAViTd065grsCqfgc2MziGfLD-Puh4kTyza34)
[2] (https://www.reddit.com/r/bash/)
[3] (/goto?url=...)
[4] (/goto?url=CAEScwHEIkXXBWhmRCod6DjAgKazfzBWK9xocf_g44HqAlakugAsmTlAeEPbwbNCt--iltO67gn6O_7nvGrbeVud7mRSJPaP7GnNrNLt3Dw6ZB7BRnWIFZoMNKQFdVbzCsO8GjYmKSHod5kI_qlH1OMr5hmgRTA)
[5] (https://www.scrapingbee.com/blog/google-goto-redirect-urls/)
*/
