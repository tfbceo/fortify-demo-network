<?php
/**
 * Restore site 1's Elementor content from content/ (written by export-content.php).
 *
 *   wp eval-file scripts/import-content.php          dry run: lists what would change
 *   wp eval-file scripts/import-content.php apply    writes it
 *
 * Creates or updates every exported page, Sitelet Page and template (matched by
 * build key, else by post type and slug), the active kit's settings, the media
 * they refer to (logo, favicon; ids remapped), the front page and the Sitelets
 * home page, then rebuilds the Theme Builder conditions cache. Posts that are
 * not in the export are left alone. This overwrites site 1's content: export
 * first if site 1 has edits that are not committed.
 *
 * It does not publish to existing office sites. New office sites receive the
 * Sitelet Pages, templates and kit from Sitelets' new-site sync.
 */

defined( 'ABSPATH' ) || exit;
require_once __DIR__ . '/lib/content-io.php';
require_once ABSPATH . 'wp-admin/includes/media.php';
require_once ABSPATH . 'wp-admin/includes/file.php';
require_once ABSPATH . 'wp-admin/includes/image.php';

if ( ! is_main_site() ) {
	WP_CLI::error( 'Run on the main site (site 1).' );
}
$apply = isset( $args[0] ) && 'apply' === $args[0];
$dir   = fx_content_dir();
if ( ! file_exists( "$dir/site.json" ) ) {
	WP_CLI::error( "No export in $dir. Run export-content.php first." );
}
$site    = json_decode( file_get_contents( "$dir/site.json" ), true );
$changes = 0;
$say     = static function ( $verb, $what ) use ( &$changes ) {
	if ( 'unchanged' !== $verb ) {
		$changes++;
	}
	WP_CLI::line( sprintf( '  %-10s %s', $verb, $what ) );
};

// 1. Media: reuse an attachment with the same file name, else upload it.
$map = array();
WP_CLI::line( 'Media:' );
foreach ( $site['media'] as $old_id => $m ) {
	$found = get_posts( array(
		'post_type'      => 'attachment',
		'post_status'    => 'inherit',
		'posts_per_page' => 1,
		'fields'         => 'ids',
		'meta_query'     => array( array( 'key' => '_wp_attached_file', 'value' => '/' . $m['file'], 'compare' => 'LIKE' ) ),
	) );
	if ( ! $found ) {
		$found = get_posts( array( 'post_type' => 'attachment', 'post_status' => 'inherit', 'posts_per_page' => 1, 'fields' => 'ids', 'meta_key' => '_wp_attached_file', 'meta_value' => $m['file'] ) );
	}
	if ( $found ) {
		$new = (int) $found[0];
		$say( 'unchanged', $m['file'] . " (attachment $new)" );
	} elseif ( $apply ) {
		$tmp = wp_tempnam( $m['file'] );
		copy( "$dir/media/{$m['file']}", $tmp );
		$new = media_handle_sideload( array( 'name' => $m['file'], 'tmp_name' => $tmp ), 0, $m['title'] );
		if ( is_wp_error( $new ) ) {
			WP_CLI::error( $new );
		}
		update_post_meta( $new, '_wp_attachment_image_alt', $m['alt'] );
		if ( '' !== $m['sitelet_media'] ) {
			update_post_meta( $new, '_sitelet_media', $m['sitelet_media'] );
		}
		$say( 'uploaded', $m['file'] . " (attachment $new)" );
	} else {
		$new = 0;
		$say( 'upload', $m['file'] );
	}
	$map[ (int) $old_id ] = array( $new, $new ? wp_get_attachment_url( $new ) : '' );
}

// 2. Kit.
WP_CLI::line( 'Kit:' );
$kit_file = json_decode( file_get_contents( "$dir/kit.json" ), true );
$kit_id   = (int) \Elementor\Plugin::$instance->kits_manager->get_active_id();
$want     = fx_content_remap_media( $kit_file['settings'], $map );
$have     = get_post_meta( $kit_id, '_elementor_page_settings', true ) ?: array();
ksort( $have );
if ( $want == $have ) {
	$say( 'unchanged', "kit $kit_id" );
} else {
	$say( 'update', "kit $kit_id" );
	if ( $apply ) {
		update_post_meta( $kit_id, '_elementor_page_settings', wp_slash( $want ) );
		clean_post_cache( $kit_id );
	}
}

// 3. Posts: pages first (parents), then templates, then Sitelet Pages.
$ids = array(); // "type/slug" => id
$labels = array( 'page' => 'Pages:', 'elementor_library' => 'Templates:', 'sitelet_page' => 'Sitelet Pages:' );
foreach ( array( 'page', 'elementor_library', 'sitelet_page' ) as $type ) {
	WP_CLI::line( $labels[ $type ] );
	foreach ( glob( "$dir/$type/*.json" ) ?: array() as $file ) {
		$e    = json_decode( file_get_contents( $file ), true );
		$id   = fx_content_find( $e );
		$data = fx_content_remap_media( $e['elementor'], $map );
		$meta = fx_content_remap_media( $e['meta'], $map );
		$name = $type . '/' . $e['post']['post_name'];

		$same = false;
		if ( $id ) {
			$p    = get_post( $id );
			$cur  = json_decode( (string) get_post_meta( $id, '_elementor_data', true ), true );
			$same = $cur == $data && $p->post_title === $e['post']['post_title'] && $p->post_status === $e['post']['post_status'] && $p->post_name === $e['post']['post_name'];
			foreach ( $meta as $k => $v ) {
				$same = $same && maybe_unserialize( get_post_meta( $id, $k, true ) ) == $v;
			}
		}
		if ( $same ) {
			$say( 'unchanged', "$name ($id)" );
			$ids[ $name ] = $id;
			continue;
		}
		$say( $id ? 'update' : 'create', $id ? "$name ($id)" : $name );
		if ( ! $apply ) {
			continue;
		}
		$postarr = array(
			'post_type'   => $type,
			'post_name'   => $e['post']['post_name'],
			'post_title'  => $e['post']['post_title'],
			'post_status' => $e['post']['post_status'],
			'menu_order'  => $e['post']['menu_order'],
		);
		if ( $id ) {
			$postarr['ID'] = $id;
			wp_update_post( wp_slash( $postarr ) );
		} else {
			$id = wp_insert_post( wp_slash( $postarr ), true );
			if ( is_wp_error( $id ) ) {
				WP_CLI::error( $id );
			}
		}
		// Content meta: exactly what the export has (runtime and cache keys aside).
		foreach ( array_keys( get_post_meta( $id ) ) as $k ) {
			if ( ! array_key_exists( $k, $meta ) && ! fx_content_skip_meta( $k ) ) {
				delete_post_meta( $id, $k );
			}
		}
		foreach ( $meta as $k => $v ) {
			update_post_meta( $id, $k, wp_slash( $v ) );
		}
		update_post_meta( $id, '_elementor_data', wp_slash( wp_json_encode( $data ) ) );
		delete_post_meta( $id, '_elementor_css' );
		delete_post_meta( $id, '_elementor_element_cache' );
		$actual = get_post_field( 'post_name', $id );
		if ( $actual !== $e['post']['post_name'] ) {
			WP_CLI::warning( "$name: slug became '$actual' (another post uses it)." );
		}
		$ids[ $name ] = $id;
	}
}
// Parents, once every page exists.
foreach ( glob( "$dir/page/*.json" ) ?: array() as $file ) {
	$e = json_decode( file_get_contents( $file ), true );
	if ( $apply && '' !== $e['post']['post_parent'] && isset( $ids[ 'page/' . $e['post']['post_name'] ], $ids[ 'page/' . $e['post']['post_parent'] ] ) ) {
		wp_update_post( array( 'ID' => $ids[ 'page/' . $e['post']['post_name'] ], 'post_parent' => $ids[ 'page/' . $e['post']['post_parent'] ] ) );
	}
}

// 4. Front page and Sitelets home page.
WP_CLI::line( 'Settings:' );
$front = '' !== $site['page_on_front'] ? get_page_by_path( $site['page_on_front'], OBJECT, 'page' ) : null;
$home  = '' !== $site['sitelet_home_page'] ? get_page_by_path( $site['sitelet_home_page'], OBJECT, 'sitelet_page' ) : null;
$want_settings = array(
	'show_on_front'                                => $site['show_on_front'],
	'page_on_front'                                => $front ? (int) $front->ID : 0,
	\SiteletsWP\Sitelets_Sync::HOME_PAGE_OPTION    => $home ? (int) $home->ID : 0,
);
foreach ( $want_settings as $opt => $val ) {
	if ( get_option( $opt ) == $val ) {
		$say( 'unchanged', "$opt = $val" );
		continue;
	}
	$say( 'update', "$opt = $val" );
	if ( $apply ) {
		update_option( $opt, $val );
	}
}

if ( $apply ) {
	if ( class_exists( '\SiteletsWP\Sitelets_Sync' ) && method_exists( '\SiteletsWP\Sitelets_Sync', 'rebuild_conditions_cache' ) ) {
		\SiteletsWP\Sitelets_Sync::rebuild_conditions_cache();
	}
	\Elementor\Plugin::$instance->files_manager->clear_cache();
	WP_CLI::success( "Applied $changes changes from $dir." );
} else {
	WP_CLI::success( "Dry run: $changes changes. Run with 'apply' to write them." );
}
