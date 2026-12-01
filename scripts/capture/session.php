<?php
/**
 * Sign-in for capture runs, without a password: creates (or ends) a WordPress
 * session for an existing user, the way a normal login does.
 *
 *   scripts/wp eval-file scripts/capture/session.php create <user_login> [minutes]
 *     prints JSON: { "token": ..., "cookies": [ { name, value, path }, ... ] }
 *   scripts/wp eval-file scripts/capture/session.php destroy <user_login> <token>
 *
 * The cookies are the same ones wp_set_auth_cookie() sends (auth + logged_in),
 * for this http:// site. The session expires on its own after [minutes]
 * (default 30); shoot.ps1 also destroys it when the run ends. No password is
 * read, stored or changed.
 */
if ( ! defined( 'ABSPATH' ) ) {
	exit;
}

// Only on the local demo network: a LocalWP site at fortify-demo.local whose
// environment type is "local". Anywhere else, refuse before touching any user.
$fx_host = wp_parse_url( network_home_url(), PHP_URL_HOST );
if ( 'fortify-demo.local' !== $fx_host || 'local' !== wp_get_environment_type() ) {
	WP_CLI::error( sprintf( 'session.php runs only on the local demo network (fortify-demo.local, environment "local"); this is %s, environment "%s".', $fx_host, wp_get_environment_type() ) );
}

$action = $args[0] ?? '';
$login  = $args[1] ?? '';
$user   = get_user_by( 'login', $login );
if ( ! $user ) {
	WP_CLI::error( "no user with login '$login'" );
}
$manager = WP_Session_Tokens::get_instance( $user->ID );

if ( 'create' === $action ) {
	$minutes    = max( 5, (int) ( $args[2] ?? 30 ) );
	$expiration = time() + $minutes * MINUTE_IN_SECONDS;
	$token      = $manager->create( $expiration );
	$auth       = wp_generate_auth_cookie( $user->ID, $expiration, 'auth', $token );
	$logged_in  = wp_generate_auth_cookie( $user->ID, $expiration, 'logged_in', $token );
	// One path for both: '/' covers the network admin, every office's /wp-admin/ and the front end.
	echo wp_json_encode( array(
		'token'   => $token,
		'expires' => $expiration,
		'cookies' => array(
			array( 'name' => AUTH_COOKIE, 'value' => $auth, 'path' => '/' ),
			array( 'name' => LOGGED_IN_COOKIE, 'value' => $logged_in, 'path' => '/' ),
		),
	) );
	return;
}

if ( 'destroy' === $action ) {
	$manager->destroy( $args[2] ?? '' );
	WP_CLI::success( "session ended for $login" );
	return;
}

WP_CLI::error( 'usage: session.php create <user_login> [minutes] | destroy <user_login> <token>' );
