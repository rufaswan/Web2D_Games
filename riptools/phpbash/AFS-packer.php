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

function fp_put( int $pos, string &$file ) : void
{
	if ( $pos < 0 || empty($file) )
		tool::error(__FUNCTION__, $pos, strlen($file));

	while ( strlen($file) & 0x7ff )
		$file .= ZERO;

	global $gp_fp;
	fseek ($gp_fp, $pos );
	fwrite($gp_fp, $file);
}

function afs_scanfile( string $dir ) : array
{
	$func = __FUNCTION__;
	$list = [];
	foreach ( scandir($dir) as $f )
	{
		if ( $f[0] === '.' )
			continue;
		if ( strlen($f) > 0x18 )
			continue;
		$path = "$dir/$f";

		if ( is_file($path) )
		{
			$size = filesize($path);
			if ( $size < 1 )
				continue;

			$ent = [
				'path' => $path,
				'name' => strtoupper($f),
				'size' => $size,
				'dir'  => 0,
			];
			$list[] = $ent;
		}

		if ( is_link($path) )
			continue;
		if ( is_dir ($path) )
		{
			$pdir = $func($path);
			if ( empty($pdir) )
				continue;

			$ent = [
				'path' => $path,
				'name' => strtoupper($f),
				'size' => 0,
				'dir'  => $pdir,
			];
			$list[] = $ent;
		}
	} // foreach ( scandir($dir) as $f )
	return $list;
}

function afs_pack_list( array &$list, int $pos ) : int
{
	$cnt = count($list);
	$size_head = 8 + $cnt * 8 + 8;
	$size_foot = $cnt * 0x30;
	$size_main = 0;
	while ( $size_head & 0x7ff )
		$size_head++;
	while ( $size_foot & 0x7ff )
		$size_foot++;
	$head = str_repeat(ZERO, $size_head);
	$foot = str_repeat(ZERO, $size_foot);

	tool::str_update($head, 0, 'AFS');
	$b = tool::chr($cnt, 4);
	tool::str_update($head, 4, $b);

	$func = __FUNCTION__;
	fp_put($pos, $head);
	$pos_head = 8;
	$pos_foot = 0;
	$pos_main = $size_head;
	foreach ( $list as $ent )
	{
		if ( ! empty($ent['dir']) )
		{
			$ent['size'] = $func($ent['dir'], $pos + $pos_main);
			$ent['name'] .= '.AFS';
		}

		$b1 = tool::chr($pos_main   , 4);
		$b2 = tool::chr($ent['size'], 4);
		tool::str_update($head, $pos_head+0, $b1);
		tool::str_update($head, $pos_head+4, $b2);
			$pos_head += 8;

		tool::str_update($foot, $pos_foot, $ent['name']);
			$pos_foot += 0x30;

		if ( empty($ent['dir']) )
		{
			$sub = tool::load($ent['path']);
			fp_put($pos + $pos_main, $sub);
		}

		$pos_main += $ent['size'];
		while ( $pos_main & 0x7ff )
			$pos_main++;
	} // foreach ( $list as $ent )

	$b1 = tool::chr($pos_main , 4);
	$b2 = tool::chr($size_foot, 4);
	tool::str_update($head, $size_head-8, $b1);
	tool::str_update($head, $size_head-4, $b2);
	fp_put($pos, $head);
	fp_put($pos + $pos_main, $foot);

	return $pos_main + $size_foot;
}

function afs_pack( string $dir ) : bool
{
	$dir = rtrim($dir, '/\\');
	tool::trace(__FUNCTION__, $dir);

	$list = afs_scanfile($dir);
	if ( empty($list) )
		return false;
	//print_r($list);

	global $gp_fp;
	$gp_fp = fopen($dir.'.afs', 'wb');
	if ( ! $gp_fp )  return false;

	afs_pack_list($list, 0);
	return true;
}
//////////////////////////////
function fp_get( int $pos, int $len ) : string
{
	if ( $pos < 0 || $len < 1 )
		tool::error(__FUNCTION__, $pos, $len);

	global $gp_fp;
	fseek($gp_fp, $pos, SEEK_SET);
	$str = fread($gp_fp, $len);

	if ( strlen($str) !== $len )
		tool::error('strlen not match', strlen($str), $len);
	return $str;
}

function afs_get_header( int $pos ) : array
{
	$head = fp_get($pos, 12);
	if ( substr($head,0,4) !== "AFS\x00" )
		return [];

	$size = tool::ordstr($head, 8, 4);
	$head = fp_get($pos, $size);

	$cnt  = tool::ordstr($head, 4, 4);
	$list = [];
	for ( $i = 8; $i < $size; $i += 8 )
	{
		$poff = tool::ordstr($head, $i+0, 4);
		$psiz = tool::ordstr($head, $i+4, 4);
		$pid  = ($i - 8) >> 3;

		if ( $poff < $size )
			continue;
		if ( $psiz < 1 )
			continue;

		$ent  = [
			'off'  => $poff + $pos ,
			'size' => $psiz ,
			'id'   => $pid  ,
			'name' => '' ,
			'time' => '' ,
		];
		$list[] = $ent;
	} // for ( $i = 8; $i < $size; $i += 8 )
	//print_r($list);

	$diff = count($list) - $cnt;
	if ( $diff === 0 )
		return $list;
	if ( $diff === 1 )
	{
		$ent = array_pop($list);
		$toc = fp_get($ent['off'], $ent['size']);

		foreach ( $list as $lk => $lv )
		{
			// 00  char[20]  name
			// 20  int16  year
			// 22  int16  month
			// 24  int16  day
			// 26  int16  hour
			// 28  int16  min
			// 2a  int16  sec
			// 2c  int32  *custom
			$toff = $lv['id'] * 0x30;
			$tnam = tool::substr0($toc, $toff);

			$time = [];
			for ( $i = 0x20; $i < 0x2c; $i += 2 )
				$time[] = tool::ordstr($toc, $toff+$i, 2);

			$list[$lk]['name'] = strtolower($tnam);
			$list[$lk]['time'] = sprintf('%04d-%02d-%02d %02d:%02d:%02d', $time[0], $time[1], $time[2], $time[3], $time[4], $time[5]);
		} // foreach ( $list as $lk => $lv )

		return $list;
	}
	else
		tool::error('AFS count', count($list), $cnt);
}

function afs_unpack_list( array &$list, int $pos, string $par) : void
{
	$func = __FUNCTION__;
	//print_r($list);
	foreach ( $list as $lk => $lv )
	{
		// detect if recursive afs
		if ( empty($lv['name']) )
			$path = sprintf('%s/%06d.bin', $par, $lv['id']);
		else
			$path = sprintf('%s/%s', $par, $lv['name']);
		printf("%8x , %8x , %s\n", $lv['off'], $lv['size'], $path);

		$afs = afs_get_header($lv['off']);
		if ( empty($afs) )
		{
			$sub = fp_get($lv['off'], $lv['size']);
			tool::save($path, $sub);
		}
		else
		{
			$dir = substr($path, 0, strrpos($path,'.'));
			$func($afs, $lv['off'], $dir);
		}
	} // foreach ( $list as $lk => $lv )
}

function afs_unpack( string $fname ) : bool
{
	tool::trace(__FUNCTION__, $fname);
	global $gp_fp;
	$gp_fp = fopen($fname, 'rb');
	if ( ! $gp_fp )  return false;

	$dir  = str_replace('.', '_', $fname);
	$list = afs_get_header(0);
	if ( empty($list) )
		return false;

	ob_start();
	afs_unpack_list($list, 0, $dir);
	$txt = ob_get_clean();
	tool::save("$dir/list.txt", $txt);
	return true;
}
//////////////////////////////
function afsfile( string $ent ) : bool
{
	if ( is_file($ent) )
		return afs_unpack($ent);
	if ( is_dir($ent) )
		return afs_pack($ent);
}

for ( $i=1; $i < $argc; $i++ )
	afsfile( $argv[$i] );
