<?php
/**
 * After a database restore: check that every Elementor CSS file in use on one site exists and matches
 * its page.
 * Run it once per site (each run is a fresh request, like a page view):
 *
 *   for u in $(scripts/wp site list --field=url); do scripts/wp --url="$u" eval-file scripts/capture/css-check.php; done
 *
 * For each file it lists (differs or missing), rebuild it in a run of its own (Elementor's own Post
 * CSS update; nothing is deleted), then check again:
 *
 *   scripts/wp --url=<site url> eval-file scripts/capture/css-check.php fix=<post id>
 *
 * Skipped: files Elementor isn't serving (no "file" meta; it rebuilds those on the next view) and
 * revisions (used only by previews).
 *
 * Why: a clip that publishes (C04, C07) makes Elementor rebuild the offices' CSS files for the new
 * content. Importing the backup puts the old content and the old "file is current" meta back but
 * leaves the newer files on disk, so a page can be served with CSS for other element IDs (unstyled).
 * One site per check and one file per rebuild: every CSS build after the first in a request adds the
 * kit's Custom CSS again (Elementor Pro), so a second build in the same run gives a kit file with the
 * Custom CSS two or more times over.
 */

$fix = 0;
foreach ( $args ?? array() as $a ) {
	if ( preg_match( '/^fix=(\d+)$/', $a, $m ) ) {
		$fix = (int) $m[1];
	}
}
if ( $fix ) {
	// The first CSS build in this run (see above).
	\Elementor\Core\Files\CSS\Post::create( $fix )->update();
	echo 'site ' . get_current_blog_id() . " post $fix: rewritten\n";
	return;
}
global $wpdb;
$n   = 0;
$bad = 0;
$dir = wp_upload_dir()['basedir'] . '/elementor/css/';
// Every post Elementor serves a CSS file for, whether or not the file is still there: Elementor
// doesn't check, so a missing file is a page linked to CSS that isn't there.
foreach ( $wpdb->get_col( "SELECT post_id FROM {$wpdb->postmeta} WHERE meta_key = '_elementor_css'" ) as $id ) {
	$id   = (int) $id;
	$meta = get_post_meta( $id, '_elementor_css', true );
	if ( ! is_array( $meta ) || 'file' !== ( $meta['status'] ?? '' ) || 'revision' === get_post_type( $id ) ) {
		continue;
	}
	$n++;
	$file = $dir . 'post-' . $id . '.css';
	if ( ! file_exists( $file ) ) {
		$bad++;
		echo 'missing: site ' . get_current_blog_id() . " post $id (" . get_post_type( $id ) . ' ' . get_post_field( 'post_name', $id ) . ")\n";
		continue;
	}
	$css = \Elementor\Core\Files\CSS\Post::create( $id );
	if ( trim( $css->get_content() ) === trim( (string) file_get_contents( $file ) ) ) {
		continue;
	}
	$bad++;
	echo 'differs: site ' . get_current_blog_id() . " post $id (" . get_post_type( $id ) . ' ' . get_post_field( 'post_name', $id ) . ")\n";
}
echo 'site ' . get_current_blog_id() . ": checked $n CSS files, $bad to rebuild\n";
