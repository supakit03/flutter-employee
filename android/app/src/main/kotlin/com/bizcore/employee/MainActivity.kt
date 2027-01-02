package com.bizcore.employee

import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity

// The fingerprint question needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        holdPhonesUpright(resources.configuration)
        super.onCreate(savedInstanceState)
    }

    // A folding phone becomes a tablet when it opens.
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        holdPhonesUpright(newConfig)
    }

    /**
     * Phones stay upright; tablets, 600 dp or more on their shortest side, turn.
     * On an iPhone and iPad, ios/Runner/Info.plist does the same.
     */
    private fun holdPhonesUpright(config: Configuration) {
        requestedOrientation =
            if (config.smallestScreenWidthDp < 600) {
                ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
            } else {
                ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
            }
    }
}
