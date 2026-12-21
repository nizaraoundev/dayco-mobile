package com.example.dayco_mobile

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.os.Bundle
import android.os.SystemClock
import android.view.View
import android.view.animation.AccelerateInterpolator
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.splashscreen.SplashScreenViewProvider
import io.flutter.embedding.android.FlutterActivity

/**
 * The app's only Android activity.
 *
 * It owns the launch experience end to end: the OS splash window (themed in
 * res/values/styles.xml, with the animated DAYCO mark from
 * res/drawable/splash_logo.xml) stays up until the Flutter engine reports its
 * first frame, then dissolves straight into that frame. There is deliberately
 * no second, Flutter-drawn splash behind it - the Dart side resolves its start
 * route in `main()` before `runApp`, so the first thing the engine paints is
 * already the real screen.
 *
 * The two things worth knowing before changing any of this:
 *
 *  - `installSplashScreen()` must run before `super.onCreate()`, because
 *    FlutterActivity's own `onCreate` swaps the window over to NormalTheme and
 *    the splash attributes would be gone by then.
 *  - `setKeepOnScreenCondition`'s predicate is polled from a pre-draw listener
 *    on the host view hierarchy. Flutter renders into a SurfaceView, whose
 *    frames do *not* make that hierarchy draw, so flipping the flag is not
 *    enough on its own - something has to ask for a traversal. That is what
 *    the `invalidate()` calls below are for. Without them the splash can sit
 *    there after the app is ready, which is the exact opposite of the point.
 */
class MainActivity : FlutterActivity() {

    private companion object {
        /**
         * Shortest time the splash is shown. It exists only so the mark's
         * entry animation is not cut off into a flicker on a warm start where
         * the engine is ready almost immediately; on a cold start the engine
         * takes longer than this anyway, so it costs nothing. Keep it at or
         * under the animation length in splash_logo_enter.xml.
         */
        const val MIN_SPLASH_MS = 420L

        /**
         * Hard ceiling. If the engine never reports a frame - a plugin
         * deadlocking in `main()`, say - the splash is dismissed anyway rather
         * than leaving the user staring at a logo forever.
         */
        const val MAX_SPLASH_MS = 5_000L

        /** Length of the hand-off to Flutter's first frame. */
        const val EXIT_MS = 220L
    }

    private var splashStartedAt = 0L
    private var readyToDismiss = false
    private var dismissScheduled = false

    override fun onCreate(savedInstanceState: Bundle?) {
        val splashScreen = installSplashScreen()
        splashStartedAt = SystemClock.uptimeMillis()

        splashScreen.setKeepOnScreenCondition { !readyToDismiss }
        splashScreen.setOnExitAnimationListener { provider -> handOffTo(provider) }

        super.onCreate(savedInstanceState)

        contentView().postDelayed({ dismissSplash() }, MAX_SPLASH_MS)
    }

    /** Called by the embedding the first time the engine paints a frame. */
    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()

        if (dismissScheduled) {
            return
        }
        dismissScheduled = true

        val shownFor = SystemClock.uptimeMillis() - splashStartedAt
        val remaining = (MIN_SPLASH_MS - shownFor).coerceAtLeast(0L)
        contentView().postDelayed({ dismissSplash() }, remaining)
    }

    private fun dismissSplash() {
        if (readyToDismiss) {
            return
        }
        readyToDismiss = true
        // Force a traversal so the keep-on-screen predicate is polled again;
        // see the class comment for why a Flutter frame does not do this.
        contentView().invalidate()
    }

    /**
     * Dissolves the splash into the app. Flutter has already drawn underneath
     * at this point, so the mark pushes forward slightly as the splash fades,
     * which reads as moving into the app rather than as one screen replacing
     * another.
     */
    private fun handOffTo(provider: SplashScreenViewProvider) {
        val splashView = provider.view
        val icon = provider.iconView

        val animators = mutableListOf<Animator>(
            ObjectAnimator.ofFloat(splashView, View.ALPHA, 1f, 0f)
        )
        animators += ObjectAnimator.ofFloat(icon, View.SCALE_X, icon.scaleX, 1.12f)
        animators += ObjectAnimator.ofFloat(icon, View.SCALE_Y, icon.scaleY, 1.12f)

        AnimatorSet().apply {
            playTogether(animators)
            duration = EXIT_MS
            interpolator = AccelerateInterpolator()
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    provider.remove()
                }
            })
            start()
        }
    }

    private fun contentView(): View = findViewById(android.R.id.content)
}
