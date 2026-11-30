package ru.pohib.playlistplayer

import android.view.HapticFeedbackConstants
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.RowScope
import androidx.compose.material3.IconButton
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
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

/** IconButton with the same opt-in haptic feedback as custom click targets. */
@Composable
fun HapticIconButton(
    onClick: () -> Unit,
    hapticsEnabled: Boolean,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    content: @Composable () -> Unit
) {
    val view = LocalView.current
    IconButton(
        onClick = {
            if (hapticsEnabled) {
                view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
            }
            onClick()
        },
        modifier = modifier,
        enabled = enabled,
        content = content
    )
}

/** TextButton with the same opt-in haptic feedback as custom click targets. */
@Composable
fun HapticTextButton(
    onClick: () -> Unit,
    hapticsEnabled: Boolean,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    content: @Composable RowScope.() -> Unit
) {
    val view = LocalView.current
    TextButton(
        onClick = {
            if (hapticsEnabled) {
                view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
            }
            onClick()
        },
        modifier = modifier,
        enabled = enabled,
        content = content
    )
}
