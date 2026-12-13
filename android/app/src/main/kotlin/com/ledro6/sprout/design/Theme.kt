package com.ledro6.sprout.design

import android.os.Build
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import com.ledro6.sprout.model.Channels
import com.ledro6.sprout.model.Settings
import com.ledro6.sprout.model.Tint

object Metrics {
    const val READABLE_WIDTH = 680
    const val CARD_RADIUS = 24
    const val CARD_PADDING = 16
    const val PIECE_OFF = 0.32f
    const val PARALLAX = 14.0
    const val GLOW_BLUR = 9f
    const val GLOW_FAINT = 0.24f
    const val GLOW_FULL = 0.68f
}

object Motion {
    val appear = spring<Float>(dampingRatio = 0.72f, stiffness = 350f)
    val enter = spring<Float>(dampingRatio = 0.85f, stiffness = 330f)
    val number = tween<Float>(300)
    const val STAGGER = 0.055
    const val PULSE_PERIOD = 1.25
    const val PULSE_LOW = 0.45f
    const val PULSE_SPREAD = 0.5
    const val CHEER_SECONDS = 2.4
    const val BLOOM_SECONDS = 1.1
    const val UNDO_SECONDS = 8.0
    const val HOLD_TO_ARRANGE = 0.8
    const val JIGGLE_PERIOD = 0.34
    const val JIGGLE_ANGLE = 1.3f
    const val ENTER_RISE = 22f
    const val WELCOME_STEP = 0.22
    const val WELCOME_LEAVE = 0.45
    const val WELCOME_SCALE = 0.86f
    const val LOGO_LAG = 0.13f
    const val LOGO_SCALE = 0.7f
    const val LOGO_SECONDS = 0.85
}

class Palette(val dark: Boolean, val accent: Color, val ink: Color) {
    val green = if (dark) Color(0xFF75DB88) else Color(0xFF18773B)
    val water = if (dark) Color(0xFF78C5FF) else Color(0xFF0566AE)
    val warn = if (dark) Color(0xFFFFB766) else Color(0xFFA54900)
    val alarm = if (dark) Color(0xFFFF9388) else Color(0xFFB82222)
    val parched = if (dark) Color(0xFFD8B1A1) else Color(0xFF794128)
    val greenSoft = Color(0xFFCFF8C9)
    val space = Color(0xFF091128)
    val spaceGlow = Color(0xFF27345E)
    val welcome = if (dark) Color(0xFF14241B) else greenSoft
    val welcomeInk = if (dark) Color.White else Color(0xFF102B19)

    fun swatch(tint: Tint): Color = channels(if (dark) tint.pale else tint.vivid)

    companion object {
        fun channels(rgb: Channels) = Color(
            (rgb.red / 255).toFloat().coerceIn(0f, 1f),
            (rgb.green / 255).toFloat().coerceIn(0f, 1f),
            (rgb.blue / 255).toFloat().coerceIn(0f, 1f),
        )
    }
}

val LocalPalette = staticCompositionLocalOf<Palette> { error("Нужна тема Sprout") }

@Composable
fun SproutTheme(settings: Settings, content: @Composable () -> Unit) {
    val dark = when (settings.theme) {
        Settings.Theme.LIGHT -> false
        Settings.Theme.DARK -> true
        Settings.Theme.SYSTEM -> isSystemInDarkTheme()
    }
    SproutTheme(dark, settings.dynamicColor, content)
}

@Composable
fun SproutTheme(dark: Boolean, dynamic: Boolean = false, content: @Composable () -> Unit) {
    val context = LocalContext.current
    val colors = when {
        dynamic && Build.VERSION.SDK_INT >= 31 -> {
            if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        }
        dark -> darkColorScheme(
            primary = Color(0xFF9BE5A6), onPrimary = Color(0xFF003914),
            primaryContainer = Color(0xFF155127), onPrimaryContainer = Color(0xFFB7F7C1),
            secondary = Color(0xFFAFD6B2), onSecondary = Color(0xFF163821),
            secondaryContainer = Color(0xFF304B37), onSecondaryContainer = Color(0xFFD4F7D6),
            background = Color(0xFF101511), surface = Color(0xFF151B16),
        )
        else -> lightColorScheme(
            primary = Color(0xFF176B36), onPrimary = Color.White,
            primaryContainer = Color(0xFFCFF8C9), onPrimaryContainer = Color(0xFF062C14),
            secondary = Color(0xFF376546), onSecondary = Color.White,
            secondaryContainer = Color(0xFFD5EBD7), onSecondaryContainer = Color(0xFF11321B),
            background = Color(0xFFF7FBF4), surface = Color(0xFFFCFFFA),
        )
    }
    val palette = remember(dark, colors) { Palette(dark, colors.primary, colors.onSurface) }
    CompositionLocalProvider(LocalPalette provides palette) {
        MaterialTheme(colorScheme = colors, content = content)
    }
}
