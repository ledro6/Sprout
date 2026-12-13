package com.ledro6.sprout.design

import android.animation.ValueAnimator
import android.graphics.Paint
import android.os.SystemClock
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.core.graphics.withSave
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.ledro6.sprout.app.LocalSprout
import com.ledro6.sprout.model.Front
import com.ledro6.sprout.model.Frolic
import com.ledro6.sprout.model.Sway
import com.ledro6.sprout.model.Tint
import com.ledro6.sprout.model.Weave
import com.ledro6.sprout.platform.Tilt
import kotlinx.coroutines.delay
import kotlin.math.abs
import kotlin.math.max

object Effects {
    const val LAST = 5
    var still by mutableStateOf(false)
    var greeting by mutableStateOf(true)
        private set
    var step by mutableIntStateOf(0)
        private set
    var middle = Rect.Zero

    fun now(): Double = SystemClock.elapsedRealtime() / 1000.0

    fun skip() {
        step = LAST
        greeting = false
    }

    suspend fun run(bloom: () -> Unit) {
        if (step >= LAST) return
        if (still || !ValueAnimator.areAnimatorsEnabled()) {
            skip()
            return
        }
        if (greeting) {
            bloom()
            delay(1_200)
            greeting = false
        }
        while (step < LAST) {
            step++
            delay(110)
        }
    }

    internal data class Wave(
        val front: Front,
        val seconds: Double,
        val colour: Tint? = null,
        val previous: List<Int>? = null,
        val frenzy: Boolean = false,
        val deletion: Boolean = false,
        val start: Double = now(),
    )

    internal var wave: Wave? by mutableStateOf(null)
        private set

    private fun point(spot: Offset) = Front.Point(spot.x.toDouble(), spot.y.toDouble())

    fun cheer(from: Rect?, density: Float) {
        val center = (from ?: middle).center / density
        wave = Wave(point(center), Motion.CHEER_SECONDS)
    }

    fun light(from: Rect?) {
        val center = (from ?: middle).center
        wave = Wave(Front.Collapse(center.x.toDouble(), center.y.toDouble()), 1.1, deletion = true)
    }

    fun douse() {
        if (wave?.deletion == true) wave = null
    }

    fun repaint(before: Tint, oldWave: Tint, after: Tint, newWave: Tint, spot: Offset) {
        if (before != after || oldWave != newWave) wave = Wave(point(spot), 1.2, colour = before)
    }

    fun reshape(before: List<Int>, after: List<Int>, front: Front) {
        if (before != after) wave = Wave(front, 1.1, previous = before)
    }

    fun frenzy(): Boolean {
        val last = wave
        if (still || last?.frenzy == true && now() - last.start < last.seconds) return false
        wave = Wave(Front.Sweep(0.65), Frolic.SECONDS, frenzy = true)
        return true
    }
}

@Composable
fun SproutBackground() {
    val context = LocalContext.current
    val settings = LocalSprout.current.settings
    val palette = LocalPalette.current
    val still = Effects.still || !ValueAnimator.areAnimatorsEnabled()
    val move = !still && settings.parallax
    LifecycleResumeEffect(move) {
        if (move) Tilt.watch(context)
        onPauseOrDispose { if (move) Tilt.unwatch() }
    }

    val shapes = remember(settings.shapes) { settings.chosen }
    val wave = if (still) null else Effects.wave
    val time = remember { mutableDoubleStateOf(Effects.now()) }
    LaunchedEffect(wave) {
        if (wave == null) return@LaunchedEffect
        do {
            withFrameNanos { time.doubleValue = Effects.now() }
        } while (time.doubleValue - wave.start < wave.seconds)
    }
    val paint = remember { Paint(Paint.ANTI_ALIAS_FLAG) }
    val weave = remember(shapes) { Weave.of(shapes.size, 2, 1, 0) }
    val tint = settings.patternTint
    val normal = Palette.channels(if (palette.dark) tint.vivid else tint.pale)
    val waveTint = Palette.channels(settings.waveTint.vivid)
    val opacity = if (palette.dark) 0.13f else 0.52f
    Canvas(
        Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)
            .onSizeChanged { Effects.middle = Rect(0f, 0f, it.width.toFloat(), it.height.toFloat()) },
    ) {
        val elapsed = if (wave == null) 0.0 else max(0.0, time.doubleValue - wave.start)
        val active = wave?.takeIf { elapsed < it.seconds }
        val frolic = if (active?.frenzy == true) Frolic(elapsed) else null
        val pixelsPerDp = density
        val width = size.width / density
        val height = size.height / density
        val dx = if (move) Tilt.shiftX else 0f
        val dy = if (move) Tilt.shiftY else 0f
        val lag = if (move && settings.sway) Tilt.lag else emptyList()
        drawIntoCanvas { canvas ->
            canvas.nativeCanvas.withSave {
                scale(pixelsPerDp, pixelsPerDp)
                for (row in -1..(height / 58).toInt() + 1) {
                    for (col in -1..(width / 52).toInt() + 1) {
                        val layer = if (lag.isEmpty()) 0 else Sway.layer(col, row, 0, Tilt.era) * 2
                        val x = col * 52f + (row and 1) * 26f + dx + (lag.getOrNull(layer) ?: 0f)
                        val y = row * 58f + dy + (lag.getOrNull(layer + 1) ?: 0f)
                        val index = weave.index(col shr 1, col and 1, row, shapes.size)
                        var shape = shapes[index]
                        var colour = normal
                        var alpha = opacity
                        var scale = 0.78f
                        if (active != null) {
                            val front = active.front
                            val turn = front.turn(x.toDouble(), y.toDouble(), width.toDouble(), height.toDouble())
                            val part = elapsed / active.seconds * 1.4 - turn
                            val crest = (1 - abs(part - 0.2) / 0.2).coerceIn(0.0, 1.0).toFloat()
                            if (frolic != null) {
                                val (beat, size) = frolic.look(turn)
                                scale *= size.toFloat()
                                if (Frolic.chaotic(beat)) {
                                    shape = (shape + beat) % SproutShapes.pieces.size
                                    colour = Palette.channels(Tint.entries[beat].vivid)
                                }
                            } else {
                                if (part < 0.2) {
                                    active.previous?.let { shape = it[index % it.size] }
                                    active.colour?.let { colour = Palette.channels(if (palette.dark) it.vivid else it.pale) }
                                }
                                val peak = if (active.deletion) palette.alarm else waveTint
                                colour = androidx.compose.ui.graphics.lerp(colour, peak, crest)
                                alpha += (0.85f - opacity) * crest
                                scale *= if (active.previous == null) 1 + 0.15f * crest else 1 - crest
                            }
                        }
                        val piece = SproutShapes.pieces[shape]
                        paint.color = colour.copy(alpha = alpha).toArgb()
                        withSave {
                            translate(x, y)
                            scale(scale, scale)
                            translate(-piece.centreX, -piece.centreY)
                            drawPath(piece.path, paint)
                        }
                    }
                }
            }
        }
    }
}
