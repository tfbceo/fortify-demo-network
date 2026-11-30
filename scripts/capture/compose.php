<?php
/**
 * Before/after sheets from two shoot.ps1 runs: one PNG per section, with rows
 * for desktop, tablet and phone, each "BEFORE | AFTER".
 *
 *   scripts/wp eval-file scripts/capture/compose.php <before dir> <after dir> <out dir> "<name>=<title>" ...
 *
 * Runs through WP-CLI only to use the site's PHP, which has GD; it reads no
 * WordPress data.
 */

$a = isset( $args ) ? $args : array_slice( $argv, 1 );
if ( count( $a ) < 4 ) {
	fwrite( STDERR, "usage: compose.php <before dir> <after dir> <out dir> \"<name>=<title>\" ...\n" );
	exit( 1 );
}
[ $before, $after, $out ] = $a;
if ( ! function_exists( 'imagecreatefrompng' ) ) {
	fwrite( STDERR, "compose.php needs PHP's GD extension.\n" );
	exit( 1 );
}
@mkdir( $out, 0777, true );
ini_set( 'memory_limit', '2G' );

$fonts = array( 'C:\\Windows\\Fonts\\segoeuib.ttf', '/System/Library/Fonts/Supplemental/Arial Bold.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf' );
$font  = '';
foreach ( $fonts as $f ) {
	if ( file_exists( $f ) && function_exists( 'imagettftext' ) ) {
		$font = $f;
		break;
	}
}
$text = static function ( $img, $size, $x, $y, $color, $s ) use ( $font ) {
	if ( $font ) {
		imagettftext( $img, $size, 0, $x, $y, $color, $font, $s );
	} else {
		imagestring( $img, 5, $x, $y - 14, $s, $color );
	}
};

// Desktop shots are scaled down so a pair fits side by side.
$rows = array( '1desktop' => array( 'Desktop · 1440 px', 0.6 ), '2tablet' => array( 'Tablet · 820 px', 0.8 ), '3phone' => array( 'Phone · 390 px', 1.0 ) );
$pad  = 32;
$gap  = 40;

foreach ( array_slice( $a, 3 ) as $arg ) {
	[ $spot, $title ] = array_pad( explode( '=', $arg, 2 ), 2, '' );
	$parts = array();
	$w     = 0;
	$h     = 70;
	foreach ( $rows as $key => [ $label, $scale ] ) {
		if ( ! file_exists( "$before/$spot-$key.png" ) || ! file_exists( "$after/$spot-$key.png" ) ) {
			fwrite( STDERR, "missing $spot-$key.png in before or after; row skipped\n" );
			continue;
		}
		$b  = imagecreatefrompng( "$before/$spot-$key.png" );
		$af = imagecreatefrompng( "$after/$spot-$key.png" );
		$bw = (int) round( imagesx( $b ) * $scale );
		$bh = (int) round( imagesy( $b ) * $scale );
		$aw = (int) round( imagesx( $af ) * $scale );
		$ah = (int) round( imagesy( $af ) * $scale );
		$parts[] = compact( 'label', 'b', 'af', 'bw', 'bh', 'aw', 'ah' );
		$w = max( $w, $pad * 2 + $bw + $gap + $aw );
		$h += 64 + max( $bh, $ah ) + $pad;
	}
	if ( ! $parts ) {
		continue;
	}
	$img   = imagecreatetruecolor( $w, $h );
	$bg    = imagecolorallocate( $img, 241, 240, 247 );
	$ink   = imagecolorallocate( $img, 30, 27, 75 );
	$muted = imagecolorallocate( $img, 110, 108, 140 );
	$red   = imagecolorallocate( $img, 190, 50, 60 );
	$green = imagecolorallocate( $img, 10, 122, 84 );
	$line  = imagecolorallocate( $img, 200, 198, 220 );
	imagefill( $img, 0, 0, $bg );
	$text( $img, 22, $pad, 46, $ink, $title ?: $spot );
	$y = 70;
	foreach ( $parts as $p ) {
		$text( $img, 15, $pad, $y + 26, $muted, $p['label'] );
		$text( $img, 14, $pad, $y + 52, $red, 'BEFORE' );
		$text( $img, 14, $pad + $p['bw'] + $gap, $y + 52, $green, 'AFTER' );
		$y += 64;
		imagecopyresampled( $img, $p['b'], $pad, $y, 0, 0, $p['bw'], $p['bh'], imagesx( $p['b'] ), imagesy( $p['b'] ) );
		imagecopyresampled( $img, $p['af'], $pad + $p['bw'] + $gap, $y, 0, 0, $p['aw'], $p['ah'], imagesx( $p['af'] ), imagesy( $p['af'] ) );
		imagerectangle( $img, $pad - 1, $y - 1, $pad + $p['bw'], $y + $p['bh'], $line );
		imagerectangle( $img, $pad + $p['bw'] + $gap - 1, $y - 1, $pad + $p['bw'] + $gap + $p['aw'], $y + $p['ah'], $line );
		$y += max( $p['bh'], $p['ah'] ) + $pad;
	}
	imagepng( $img, "$out/$spot.png", 6 );
	echo "$out/$spot.png {$w}x{$h}\n";
	$img = null;
}
