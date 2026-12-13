package com.ledro6.sprout

import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeOut
import androidx.compose.animation.core.tween
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.repeatOnLifecycle
import com.ledro6.sprout.model.Lang
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import com.ledro6.sprout.app.LocalSprout
import com.ledro6.sprout.app.Sprout
import com.ledro6.sprout.ar.ArActivity
import com.ledro6.sprout.design.Effects
import com.ledro6.sprout.design.Motion
import com.ledro6.sprout.design.SproutTheme
import com.ledro6.sprout.model.Settings
import com.ledro6.sprout.platform.Feel
import com.ledro6.sprout.platform.Lock
import com.ledro6.sprout.platform.Platform
import com.ledro6.sprout.ui.Go
import com.ledro6.sprout.ui.SproutRoot
import com.ledro6.sprout.ui.Tab
import com.ledro6.sprout.ui.onboarding.LockScreen
import com.ledro6.sprout.ui.onboarding.TourGate
import com.ledro6.sprout.ui.onboarding.TourScreen
import com.ledro6.sprout.ui.onboarding.Welcome
import kotlinx.coroutines.delay

/**
 * Единственный экран-активити: всё приложение — Compose. Здесь — то, что на
 * iPhone делает корень: часы сада, заставка, знакомство, замок, напоминания
 * при уходе с экрана и возвращение к саду, который мог полить виджет.
 */
class MainActivity : AppCompatActivity() {
    private val sprout by lazy { Sprout.get(this) }

    /** Вкладка из ярлыка на значке. */
    private var asked by mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        Platform.speak(this)
        val settings = sprout.settings
        if (!counted) {
            settings.launched()
            counted = true
        }
        asked = intent?.getStringExtra(TAB)
        setContent {
            CompositionLocalProvider(LocalSprout provides sprout) {
                SproutTheme(settings) { Content(settings) }
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun Content(settings: Settings) {
        val dark = when (settings.theme) {
            Settings.Theme.SYSTEM -> isSystemInDarkTheme()
            Settings.Theme.LIGHT -> false
            Settings.Theme.DARK -> true
        }
        DisposableEffect(dark) {
            enableEdgeToEdge(
                statusBarStyle = SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT) { dark },
                navigationBarStyle = SystemBarStyle.auto(LIGHT_SCRIM, DARK_SCRIM) { dark },
            )
            onDispose {}
        }
        val nav = rememberNavController()
        val go = remember(nav) { Go(nav) { ids -> startActivity(ArActivity.intent(this, ids)) } }
        LaunchedEffect(Unit) { Effects.run { Feel.sprout() } }
        // После возврата пересчитываем прошедшее время одним тактом.
        LaunchedEffect(Unit) {
            lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
                while (true) {
                    sprout.garden.advance()
                    delay(60_000)
                }
            }
        }
        // Вкладка из ярлыка — когда навигация уже собрана: на холодном старте
        // эффект успевает раньше, чем `NavHost` задаст граф, и переход упал бы.
        val entry by nav.currentBackStackEntryAsState()
        val ready = entry != null
        LaunchedEffect(asked, ready) {
            if (!ready) return@LaunchedEffect
            val route = asked ?: return@LaunchedEffect
            Tab.entries.firstOrNull { it.route == route }?.let { go.tab(it) }
            asked = null
        }
        LaunchedEffect(settings.seasons) { sprout.settle() }
        Box(Modifier.fillMaxSize()) {
            SproutRoot(nav, go)
            AnimatedVisibility(Effects.greeting, exit = fadeOut(tween((Motion.WELCOME_LEAVE * 1000).toInt()))) { Welcome() }
            val touring = !settings.toured && Effects.step >= Effects.LAST && !Lock.locked
            if (touring || (TourGate.open && !Lock.locked)) {
                TourScreen {
                    settings.toured = true
                    TourGate.open = false
                }
            }
            if (Lock.locked) LockScreen() else GardenDialogs()
        }
    }

    @androidx.compose.runtime.Composable
    private fun GardenDialogs() {
        val garden = sprout.garden
        val bin = sprout.bin
        if (garden.unreadable || garden.writeFailed) {
            AlertDialog(
                onDismissRequest = {},
                text = { Text(stringResource(if (garden.unreadable) R.string.garden_read_error else R.string.garden_write_error)) },
                confirmButton = {
                    TextButton(onClick = { if (garden.unreadable) garden.reload() else garden.save() }) {
                        Text(Lang.text("Ещё раз"))
                    }
                },
                dismissButton = {
                    TextButton(onClick = { if (garden.unreadable) finish() else moveTaskToBack(true) }) {
                        Text(Lang.text("Закрыть"))
                    }
                },
            )
            return
        }
        val removal = bin.confirmRemoval ?: return
        val plant = garden.plant(removal.first) ?: return
        AlertDialog(
            onDismissRequest = { bin.confirmRemoval = null },
            title = { Text(stringResource(R.string.confirm_remove_plant, plant.name)) },
            confirmButton = {
                TextButton(onClick = {
                    bin.confirmRemoval = null
                    bin.toss(plant.id, removal.second)
                }) { Text(Lang.text("Удалить")) }
            },
            dismissButton = {
                TextButton(onClick = { bin.confirmRemoval = null }) { Text(Lang.text("Отмена")) }
            },
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra(TAB)?.let { asked = it }
    }

    override fun onStart() {
        super.onStart()
        // Сад под замком — спрашиваем отпечаток, как только экран виден.
        Lock.unlock(this)
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(!Lock.on)
    }

    companion object {
        const val TAB = "tab"
        private val LIGHT_SCRIM = Color.argb(0xE6, 0xFF, 0xFF, 0xFF)
        private val DARK_SCRIM = Color.argb(0x80, 0x1B, 0x1B, 0x1B)

        /** Запуск считается один раз на процесс, а не на каждый поворот экрана. */
        private var counted = false
    }
}
