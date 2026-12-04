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

$gp_fp = 0;

function fp2str( int $pos, int $len ) : string
{
	if ( $pos < 0 || $len < 1 )
		tool::error('fp2str < 0', $pos, $len);

	global $gp_fp;
	fseek($gp_fp, $pos, SEEK_SET);
	$bin = fread($gp_fp, $len);
	if ( strlen($bin) !== $len )
		tool::error('fpstr not enough data', strlen($bin), $len);
	return $bin;
}
//////////////////////////////
function corparty_unpack( string $fname ) : void
{
	global $gp_fp;
	$gp_fp = fopen($fname, 'rb');
	if ( ! $gp_fp )  return;

	$head = fp2str(0, 0x800);
	if ( substr($head,0,4) !== 'PACK' )
		return;

	$cnt  = tool::ordstr($head, 4, 4);
	$size = 0xc + $cnt * 0x90;
	$head = fp2str(0, $size);

	$dir = str_replace('.', '_', $fname);
	$txt = '';
	for ( $i=0; $i < $cnt; $i++ )
	{
		$pos = 0xc + $i * 0x90;

		// 00
		// 04
		// 08  int32  offset
		// 0c  int32  size
		// 10  char[80]  name
		$off = tool::ordstr ($head, $pos +  8, 4);
		$siz = tool::ordstr ($head, $pos + 12, 4);
		$nam = tool::substr0($head, $pos + 16);
			$nam = strtolower($nam);

		$log = sprintf("%8x , %8x , %s\n", $off, $siz, $nam);
		echo $log;
		$txt .= $log;

		$sub = fp2str($off, $siz);
		tool::save("$dir/$nam", $sub);
	} // for ( $i=0; $i < $cnt; $i++ )

	tool::save("$dir/list.txt", $txt);
}

function corparty( string $ent ) : void
{
	if ( is_file($ent) )
		corparty_unpack($ent);
	//if ( is_dir($ent) )
		//corparty_pack($ent);
}

tool::argv_callback($argv, 'corparty');

