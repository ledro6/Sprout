package com.ledro6.sprout.ar

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.core.net.toUri
import com.ledro6.sprout.R
import com.ledro6.sprout.model.Lang
import com.ledro6.sprout.app.LocalSprout
import com.ledro6.sprout.app.Sprout
import com.ledro6.sprout.design.SproutTheme
import com.ledro6.sprout.platform.Lock
import com.ledro6.sprout.platform.Platform

/**
 * AR — отдельным экраном поверх сада: камере и сцене нужно всё окно. Сад
 * тот же, поливы идут в него же.
 */
class ArActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        Platform.speak(this)
        val sprout = Sprout.get(this)
        val ids = intent.getStringArrayExtra(PLANTS)?.toList().orEmpty()
        setContent {
            CompositionLocalProvider(LocalSprout provides sprout) {
                // Поверх камеры читается тёмная тема: светлые плашки на фото слепят.
                SproutTheme(dark = true, dynamic = sprout.settings.dynamicColor) {
                    // До первого кадра камеры и создания сессии ARCore.
                    var ready by rememberSaveable { mutableStateOf(false) }
                    if (ready) {
                        ArScreen(ids, close = ::finish)
                    } else {
                        AlertDialog(
                            onDismissRequest = ::finish,
                            text = {
                                Column {
                                    Text(stringResource(R.string.ar_provider_notice))
                                    TextButton(onClick = {
                                        val url = "https://policies.google.com/privacy".toUri()
                                        runCatching { startActivity(Intent(Intent.ACTION_VIEW, url)) }
                                    }) { Text(stringResource(R.string.google_privacy_policy)) }
                                }
                            },
                            confirmButton = {
                                TextButton(onClick = { ready = true }) { Text(Lang.text("Открыть")) }
                            },
                            dismissButton = {
                                TextButton(onClick = ::finish) { Text(Lang.text("Отмена")) }
                            },
                        )
                    }
                }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        // Сад заперли, пока AR был в фоне, — отпирают его на главном экране.
        if (Lock.locked) finish()
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(!Lock.on)
    }

    companion object {
        private const val PLANTS = "plants"

        fun intent(context: Context, ids: List<String>): Intent =
            Intent(context, ArActivity::class.java).putExtra(PLANTS, ids.toTypedArray())
    }
}
