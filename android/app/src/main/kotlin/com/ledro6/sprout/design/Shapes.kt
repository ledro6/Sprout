package com.ledro6.sprout.design

import android.graphics.Path
import androidx.core.graphics.PathParser
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** Координаты макета общие с ios-native/Sprout/Design/Background/Shapes.swift. */
object SproutShapes {
    const val LOGO_W = 74.9208f
    const val LOGO_H = 137.5099f
    const val LOGO_STROKE = 7.4455f
    const val PIECE_W = 50.2067f
    const val PIECE_H = 42.2327f

    private fun path(data: String): Path = requireNotNull(PathParser.createPathFromPathData(data))

    val logoLeaves = listOf(
        path("M24.896 70.2674 L0 49.3268 L0 85.8565 L24.896 108.8912 Z"),
        path("M24.896 123.5496 L24.896 108.8912"),
        path("M37.693 63.5198 L37.693 115.4059 L74.9207 85.6238 L74.9207 32.1089 Z"),
        path("M37.693 115.4059 L37.693 137.5099"),
        path("M39.787 13.9604 L23.4999 27.2228 L23.4999 50.0248 L26.99 54.2129 L39.787 43.2772 Z"),
    )
    val logoDrops = listOf(
        path("M2.0941 39.9268 L8.609 26.5248 L15.5891 39.9268 L8.609 46.0694 Z"),
        path("M47.698 23.2939 L59.1552 0 L71.4307 23.2939 L59.1552 33.9703 Z"),
    )
    val logoParts = listOf(
        listOf(2, 3) to emptyList<Int>(),
        listOf(0, 1) to emptyList<Int>(),
        listOf(4) to emptyList<Int>(),
        emptyList<Int>() to listOf(0),
        emptyList<Int>() to listOf(1),
    )

    class Piece(val path: Path, val centreX: Float = 15.2097f, val centreY: Float = PIECE_H / 2)

    private val leaf = path(
        "M50.2067 0 C50.2067 16.0251 38.9675 42.2327 25.1033 42.2327 " +
            "C11.2391 42.2327 0 16.0251 0 0 C25.1033 0 11.2391 31.4466 25.1033 31.4466 " +
            "C38.9675 31.4466 25.1033 0 50.2067 0 Z",
    )
    private val drop = path(
        "M30.4193 27.0336 C30.4193 35.4278 23.6097 42.2327 15.2097 42.2327 " +
            "C6.8096 42.2327 0 35.4278 0 27.0336 C0 18.6393 14.513 0 15.2097 0 " +
            "C15.9063 0 30.4193 18.6393 30.4193 27.0336 Z",
    )
    private val flower = Path().apply {
        repeat(5) { petal ->
            val angle = -PI / 2 + petal * 2 * PI / 5
            addCircle(15.2097f + 8.4f * cos(angle).toFloat(), PIECE_H / 2 + 8.4f * sin(angle).toFloat(), 6.8f, Path.Direction.CW)
        }
        addCircle(15.2097f, PIECE_H / 2, 4.6f, Path.Direction.CW)
    }
    private val pot = path("M3.4 12.8 L27 12.8 L23.8 35 Q23.5 37 21.5 37 L9 37 Q7 37 6.7 35 Z").apply {
        addRoundRect(0f, 5.4f, 30.4193f, 12.8f, 1.6f, 1.6f, Path.Direction.CW)
    }
    val pieces = listOf(Piece(leaf, PIECE_W / 2), Piece(drop), Piece(flower), Piece(pot))
}
