<?php
/**
 * Shared by export-content.php and import-content.php: what site 1 content is
 * kept in content/, and how each item is identified across installs.
 *
 * Identity: a post's _fortify_build_key when it has one (the posts the build
 * scripts made), otherwise post type + slug (posts made in the editor).
 */

defined( 'ABSPATH' ) || exit;

const FX_CONTENT_TYPES = array( 'page', 'sitelet_page', 'elementor_library' );

/** Post meta that is runtime state or cache, never content. */
const FX_CONTENT_SKIP_META = array(
	'_edit_lock', '_edit_last', '_wp_old_slug', '_wp_old_date', '_encloseme', '_pingme', '_wp_trash_meta_status', '_wp_trash_meta_time',
	'_elementor_css', '_elementor_element_cache', '_elementor_page_assets', '_elementor_controls_usage', '_elementor_screenshot',
	'_elementor_screenshot_failed', '_elementor_inline_svg', '_elementor_data', '_fortify_build_hash',
	'_multisite_sitelet_published_date', '_multisite_sitelet_published_by',
	'_elementor_data_last_editor', '_elementor_global_class_usage_indexed', '_elementor_global_class_usage_indexed_preview',
);

/** Whether a post meta key is runtime state (skip list, or Elementor's per-install migration flags). */
function fx_content_skip_meta( $key ) {
	return in_array( $key, FX_CONTENT_SKIP_META, true ) || 0 === strpos( $key, '_elementor_migrations_state' );
}

/** content/ in the repo, or the folder in FORTIFY_CONTENT_DIR (for tests). */
function fx_content_dir() {
	$dir = getenv( 'FORTIFY_CONTENT_DIR' );
	return $dir ? rtrim( $dir, '/\\' ) : dirname( __DIR__, 2 ) . '/content';
}

/** Published Elementor posts of the exported types on the current site, plus the active kit. */
function fx_content_posts() {
	$kit_id = (int) \Elementor\Plugin::$instance->kits_manager->get_active_id();
	$posts  = get_posts( array(
		'post_type'      => FX_CONTENT_TYPES,
		'post_status'    => 'publish',
		'posts_per_page' => -1,
		'orderby'        => 'ID',
		'order'          => 'ASC',
		'meta_key'       => '_elementor_edit_mode',
		'meta_value'     => 'builder',
	) );
	return array_values( array_filter( $posts, static fn( $p ) => (int) $p->ID !== $kit_id ) );
}

/** Stable identity of a post: [build key or '', post type, slug]. */
function fx_content_identity( WP_Post $p ) {
	return array( (string) get_post_meta( $p->ID, '_fortify_build_key', true ), $p->post_type, $p->post_name );
}

/** File name (without directory) for a post's export. */
function fx_content_file( WP_Post $p ) {
	return $p->post_type . '/' . $p->post_name . '.json';
}

function fx_content_json( $data ) {
	return wp_json_encode( $data, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE ) . "\n";
}

/** Find the post an export entry belongs to on this site, or 0. */
function fx_content_find( array $entry ) {
	if ( ! empty( $entry['build_key'] ) ) {
		$ids = get_posts( array(
			'post_type'      => $entry['post']['post_type'],
			'post_status'    => 'any',
			'meta_key'       => '_fortify_build_key',
			'meta_value'     => $entry['build_key'],
			'posts_per_page' => 1,
			'fields'         => 'ids',
		) );
		if ( $ids ) {
			return (int) $ids[0];
		}
	}
	$p = get_page_by_path( $entry['post']['post_name'], OBJECT, $entry['post']['post_type'] );
	return $p ? (int) $p->ID : 0;
}

/**
 * Replace media attachment ids and URLs throughout a value, using
 * $map: old id => [ new id, new url ]. Elementor stores images as
 * { "id": 21, "url": "..." }.
 */
function fx_content_remap_media( $value, array $map ) {
	if ( ! is_array( $value ) ) {
		return $value;
	}
	if ( isset( $value['id'], $value['url'] ) && isset( $map[ (int) $value['id'] ] ) ) {
		[ $value['id'], $value['url'] ] = $map[ (int) $value['id'] ];
	}
	foreach ( $value as $k => $v ) {
		$value[ $k ] = fx_content_remap_media( $v, $map );
	}
	return $value;
}

/** Hash of a post's Elementor content, used by the build scripts' edit guard. */
function fx_content_hash( $post_id ) {
	return md5( (string) get_post_meta( $post_id, '_elementor_data', true ) . '|' . maybe_serialize( get_post_meta( $post_id, '_elementor_page_settings', true ) ) );
}

/**
 * Edit guard for the build scripts. Site 1's Elementor editor is the source of
 * content (exported to content/), so a build script may overwrite a post only
 * while it still holds exactly what a build script last wrote. Stops the
 * script otherwise, unless the environment variable FORTIFY_FORCE=1 is set.
 */
function fx_guard_unedited( $post_id, $label ) {
	if ( getenv( 'FORTIFY_FORCE' ) ) {
		return;
	}
	$recorded = (string) get_post_meta( $post_id, '_fortify_build_hash', true );
	if ( '' !== $recorded && hash_equals( $recorded, fx_content_hash( $post_id ) ) ) {
		return;
	}
	WP_CLI::error( sprintf(
		"%s (post %d) %s, so this script will not overwrite it. Site 1 is the source of content: keep it with scripts/export-content.php. To overwrite it with this script's version anyway, run with FORTIFY_FORCE=1.",
		$label,
		$post_id,
		'' === $recorded ? 'has no record of a build-script run (made, edited or restored outside the build scripts)' : 'was edited after this script last built it'
	) );
}

/** Record that a build script has just written this post (see fx_guard_unedited()). */
function fx_record_build( $post_id ) {
	update_post_meta( $post_id, '_fortify_build_hash', fx_content_hash( $post_id ) );
}
