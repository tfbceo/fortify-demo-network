<?php
/**
 * Export site 1's Elementor content into content/ (the source of truth since
 * 2026-11-30: edit on site 1 in the Elementor editor, then export and commit).
 *
 *   wp eval-file scripts/export-content.php
 *
 * Writes, replacing what was there:
 *   content/page/<slug>.json               corporate pages
 *   content/sitelet_page/<slug>.json       Sitelet Pages (locks are part of their Elementor data)
 *   content/elementor_library/<slug>.json  header, footer and other published templates
 *   content/kit.json                       the active Elementor kit's settings
 *   content/site.json                      front page, Sitelet home page, media list
 *   content/media/<file>                   images the content refers to by id (logo, favicon)
 * Only published posts built with Elementor are exported. Restore with
 * scripts/import-content.php.
 */

defined( 'ABSPATH' ) || exit;
require_once __DIR__ . '/lib/content-io.php';

if ( ! is_main_site() ) {
	WP_CLI::error( 'Run on the main site (site 1).' );
}

$dir = fx_content_dir();
// Start clean, so pages deleted on site 1 disappear from the export too.
foreach ( array_merge( FX_CONTENT_TYPES, array( 'media' ) ) as $sub ) {
	foreach ( glob( "$dir/$sub/*" ) ?: array() as $f ) {
		unlink( $f );
	}
	wp_mkdir_p( "$dir/$sub" );
}

$media = array(); // attachment id => true, collected from content.
$collect = static function ( $value ) use ( &$collect, &$media ) {
	if ( ! is_array( $value ) ) {
		return;
	}
	if ( isset( $value['id'], $value['url'] ) && is_numeric( $value['id'] ) && 'attachment' === get_post_type( (int) $value['id'] ) ) {
		$media[ (int) $value['id'] ] = true;
	}
	foreach ( $value as $v ) {
		$collect( $v );
	}
};

$count = 0;
foreach ( fx_content_posts() as $p ) {
	[ $key, $type, $slug ] = fx_content_identity( $p );
	$meta = array();
	foreach ( get_post_meta( $p->ID ) as $k => $values ) {
		if ( fx_content_skip_meta( $k ) ) {
			continue;
		}
		$meta[ $k ] = count( $values ) > 1 ? array_map( 'maybe_unserialize', $values ) : maybe_unserialize( $values[0] );
	}
	ksort( $meta );
	$data = json_decode( (string) get_post_meta( $p->ID, '_elementor_data', true ), true ) ?: array();
	$collect( $data );
	$collect( $meta );
	$parent = $p->post_parent ? get_post( $p->post_parent ) : null;
	$entry = array(
		'build_key' => $key,
		'post'      => array(
			'post_type'   => $type,
			'post_name'   => $slug,
			'post_title'  => $p->post_title,
			'post_status' => $p->post_status,
			'post_parent' => $parent ? $parent->post_name : '',
			'menu_order'  => (int) $p->menu_order,
		),
		'meta'      => $meta,
		'elementor' => $data,
	);
	file_put_contents( "$dir/" . fx_content_file( $p ), fx_content_json( $entry ) );
	$count++;
}

// Kit.
$kit_id   = (int) \Elementor\Plugin::$instance->kits_manager->get_active_id();
$settings = get_post_meta( $kit_id, '_elementor_page_settings', true ) ?: array();
$collect( $settings );
ksort( $settings );
file_put_contents( "$dir/kit.json", fx_content_json( array(
	'post_title' => get_the_title( $kit_id ),
	'settings'   => $settings,
) ) );

// Media the content refers to by id.
$media_list = array();
foreach ( array_keys( $media ) as $id ) {
	$file = get_attached_file( $id );
	if ( ! $file || ! file_exists( $file ) ) {
		WP_CLI::warning( "Attachment $id has no file; skipped." );
		continue;
	}
	copy( $file, "$dir/media/" . basename( $file ) );
	$media_list[ $id ] = array(
		'file'         => basename( $file ),
		'title'        => get_the_title( $id ),
		'alt'          => (string) get_post_meta( $id, '_wp_attachment_image_alt', true ),
		'sitelet_media' => (string) get_post_meta( $id, '_sitelet_media', true ),
	);
}

$front = (int) get_option( 'page_on_front' );
$home  = (int) get_option( \SiteletsWP\Sitelets_Sync::HOME_PAGE_OPTION );
file_put_contents( "$dir/site.json", fx_content_json( array(
	'show_on_front'     => get_option( 'show_on_front' ),
	'page_on_front'     => $front ? get_post_field( 'post_name', $front ) : '',
	'sitelet_home_page' => $home ? get_post_field( 'post_name', $home ) : '',
	'media'             => $media_list,
	'versions'          => array(
		'wordpress'     => get_bloginfo( 'version' ),
		'elementor'     => ELEMENTOR_VERSION,
		'elementor_pro' => defined( 'ELEMENTOR_PRO_VERSION' ) ? ELEMENTOR_PRO_VERSION : '',
		'sitelets'      => defined( 'MULTISITE_SITELETS_VERSION' ) ? MULTISITE_SITELETS_VERSION : '',
	),
) ) );

WP_CLI::success( sprintf( 'Exported %d posts, the kit and %d media files to %s', $count, count( $media_list ), $dir ) );
