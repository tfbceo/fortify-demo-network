<?php
/**
 * C01 staging (changes the demo; not recorded). Back up the database first and import it afterwards.
 *
 *   scripts/wp eval-file scripts/capture/clips/C01-stage.php --user=wpdemo
 *
 * No heading in the demo has a colour-only lock: every heading locks its whole Style section. For
 * C01's office half, Office Home's hero headline (81dc436) gets the lock C01 shows being switched on:
 * its Style section unlocked, Text Color locked. The master (site 1, post 121) is changed and
 * published to Tampa only, through Sitelets' own publish routine, as "Publish to Sitelets" does.
 */

defined( 'ABSPATH' ) || exit;

const C01_HEADING = '81dc436';
const C01_TAMPA   = 8;
const C01_MASTER  = 121;

if ( ! is_main_site() ) {
	WP_CLI::error( 'Run on the main site (site 1).' );
}
if ( ! get_current_user_id() ) {
	WP_CLI::error( 'Run with --user=<network admin login>, so the publish has a publisher.' );
}

$lock = '_' . MULTISITE_SITELETS_PERMISSIONS_SLUG . '_permissions'; // "_multisite_sitelet_permissions"
$data = json_decode( get_post_meta( C01_MASTER, '_elementor_data', true ), true );
$found = false;
$walk = static function ( array $els ) use ( &$walk, &$found, $lock ) {
	foreach ( $els as $i => $el ) {
		if ( C01_HEADING === $el['id'] ) {
			unset( $els[ $i ]['settings'][ 'section_title_style' . $lock ] );
			$els[ $i ]['settings'][ 'title_color' . $lock ] = 'yes';
			$found = true;
		}
		if ( ! empty( $el['elements'] ) ) {
			$els[ $i ]['elements'] = $walk( $el['elements'] );
		}
	}
	return $els;
};
$data = $walk( $data );
if ( ! $found ) {
	WP_CLI::error( 'Heading ' . C01_HEADING . ' not found in post ' . C01_MASTER . '.' );
}
update_post_meta( C01_MASTER, '_elementor_data', wp_slash( wp_json_encode( $data ) ) );
WP_CLI::line( 'Master: ' . C01_HEADING . ' Style section unlocked, Text Color locked.' );

$publisher = null;
foreach ( $GLOBALS['wp_filter']['admin_init']->callbacks ?? array() as $callbacks ) {
	foreach ( $callbacks as $cb ) {
		if ( is_array( $cb['function'] ) && is_object( $cb['function'][0] ) && method_exists( $cb['function'][0], 'update_sitelet_posts' ) ) {
			$publisher = $cb['function'][0];
		}
	}
}
if ( ! $publisher ) {
	WP_CLI::error( 'Sitelets publisher not found.' );
}
$publisher->update_sitelet_posts( array( get_post( C01_MASTER ) ), C01_TAMPA );
\Elementor\Plugin::$instance->files_manager->clear_cache();
switch_to_blog( C01_TAMPA );
\Elementor\Plugin::$instance->files_manager->clear_cache();
restore_current_blog();
WP_CLI::success( 'Published Office Home to Tampa only. Import the database backup after recording.' );
