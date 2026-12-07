<?php
/**
 * After a database restore: check that every Elementor CSS file in use matches its page.
 *
 *   scripts/wp eval-file scripts/capture/css-check.php        (read-only: lists files that differ)
 *   scripts/wp eval-file scripts/capture/css-check.php fix    (rewrites only those files)
 *
 * Why: a clip that publishes (C04, C07) rewrites the offices' CSS files for the new content. Importing
 * the backup puts the old content and the old "file is current" meta back but leaves the newer files
 * on disk, so the page is served with CSS for other element IDs (unstyled) until the file is rebuilt.
 * "fix" rebuilds each differing file from the restored content with Elementor's own Post CSS update.
 * Nothing is deleted. Runs over every site; files Elementor isn't serving (no "file" meta) are skipped,
 * as Elementor rebuilds those on the next view.
 */

$fix = in_array( 'fix', $args ?? array(), true );
$n   = 0;
$bad = 0;
foreach ( get_sites( array( 'number' => 500 ) ) as $site ) {
	switch_to_blog( $site->blog_id );
	$dir = wp_upload_dir()['basedir'] . '/elementor/css/';
	foreach ( glob( $dir . 'post-*.css' ) ?: array() as $file ) {
		$id   = (int) preg_replace( '/\D/', '', basename( $file ) );
		$meta = get_post_meta( $id, '_elementor_css', true );
		if ( ! is_array( $meta ) || 'file' !== ( $meta['status'] ?? '' ) ) {
			continue;
		}
		$n++;
		$css = \Elementor\Core\Files\CSS\Post::create( $id );
		if ( trim( $css->get_content() ) === trim( (string) file_get_contents( $file ) ) ) {
			continue;
		}
		$bad++;
		echo "differs: site {$site->blog_id} post $id (" . get_post_type( $id ) . ' ' . get_post_field( 'post_name', $id ) . ')';
		if ( $fix ) {
			$css->update();
			echo ': rewritten';
		}
		echo "\n";
	}
	restore_current_blog();
}
echo "checked $n CSS files, $bad differ" . ( $fix && $bad ? ' (rewritten)' : '' ) . "\n";
