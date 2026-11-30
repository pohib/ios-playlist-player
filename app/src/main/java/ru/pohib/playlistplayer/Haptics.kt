package ru.pohib.playlistplayer

import android.view.HapticFeedbackConstants
import androidx.compose.foundation.clickable
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.platform.LocalView

/**
 * Adds system tap feedback to custom Compose click targets while respecting
 * the user's global haptics preference.
 */
fun Modifier.hapticClickable(
    enabled: Boolean = true,
    hapticsEnabled: Boolean = true,
    onClick: () -> Unit
): Modifier = composed {
    val view = LocalView.current
    clickable(enabled = enabled) {
        if (hapticsEnabled) {
            view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
        }
        onClick()
    }
}
