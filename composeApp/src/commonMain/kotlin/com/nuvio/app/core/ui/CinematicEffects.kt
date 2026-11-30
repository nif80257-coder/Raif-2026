package com.nuvio.app.core.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * The four surface effects the interface borrows from the CINEMAX app, written for Compose.
 *
 * They are decoration only: each one draws on top of a layout that is already complete, so a card
 * that uses one sits in exactly the same place and reads exactly the same without it. Every one of
 * them stops moving under Reduce Motion and on a screen that is not in front — see
 * [rememberDecorativeMotionAllowed] — leaving a still frame of the same drawing.
 *
 * A fifth effect, a highlight crossing live content, is already here as `Modifier.shimmer()` in
 * `Shimmer.kt`; use that one instead of adding a second sweep.
 */

/** A light that travels around the outline of a card. Draw it over a poster that is saved or in progress. */
@Composable
fun Modifier.borderBeam(
    shape: Shape,
    color: Color = Color.Unspecified,
    lineWidth: Dp = NuvioTokens.Border.thin,
    durationMillis: Int = 5200,
    active: Boolean = true,
): Modifier {
    val accent = if (color == Color.Unspecified) MaterialTheme.nuvio.colors.accent else color
    val phase = rememberSweepPhase(
        running = active && rememberDecorativeMotionAllowed(),
        durationMillis = durationMillis,
        restingPhase = 0.12f,
    )
    return drawWithCache {
        val outlinePath = shape.createOutline(size, layoutDirection, this).toBeamPath()
        val pivot = Offset(size.width / 2f, size.height / 2f)
        // The stroke is drawn twice the requested width and clipped to the shape, so the light
        // hugs the inside of the edge instead of bleeding onto whatever sits beside the card.
        val strokeWidth = lineWidth.toPx() * 2f
        val stops = arrayOf(
            0f to Color.Transparent,
            0.32f to Color.Transparent,
            0.44f to accent.copy(alpha = 0.45f),
            0.5f to accent,
            0.56f to accent.copy(alpha = 0.45f),
            0.68f to Color.Transparent,
            1f to Color.Transparent,
        )
        onDrawBehind {
            if (strokeWidth <= 0f) return@onDrawBehind
            withTransform({ rotate(phase.value * 360f, pivot) }) {
                clipPath(outlinePath) {
                    drawPath(
                        path = outlinePath,
                        brush = Brush.sweepGradient(*stops, center = pivot),
                        style = Stroke(width = strokeWidth, cap = StrokeCap.Round),
                    )
                }
            }
        }
    }
}

/** A hairline under a section title with one bright pass travelling along it. */
@Composable
fun BeamRule(
    modifier: Modifier = Modifier,
    color: Color = Color.Unspecified,
    thickness: Dp = NuvioTokens.Border.hairline,
    durationMillis: Int = 3600,
    active: Boolean = true,
) {
    val accent = if (color == Color.Unspecified) MaterialTheme.nuvio.colors.accent else color
    val phase = rememberSweepPhase(
        running = active && rememberDecorativeMotionAllowed(),
        durationMillis = durationMillis,
        restingPhase = 0.3f,
    )
    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(thickness)
            .drawWithCache {
                val bandWidth = size.width * 0.3f
                val stops = arrayOf(
                    0f to Color.Transparent,
                    0.5f to accent,
                    1f to Color.Transparent,
                )
                onDrawBehind {
                    drawRect(accent.copy(alpha = 0.16f))
                    if (bandWidth <= 0f) return@onDrawBehind
                    val start = (size.width + bandWidth) * phase.value - bandWidth
                    drawRect(
                        brush = Brush.horizontalGradient(*stops, startX = start, endX = start + bandWidth),
                        topLeft = Offset(start, 0f),
                        size = Size(bandWidth, size.height),
                    )
                }
            },
    )
}

/** A dim room with two washes of colour drifting through it, for a profile or an empty screen. */
@Composable
fun AuroraField(
    modifier: Modifier = Modifier,
    colors: List<Color> = emptyList(),
    durationMillis: Int = 18000,
    active: Boolean = true,
) {
    val accent = MaterialTheme.nuvio.colors.accent
    val washes = if (colors.size >= 2) colors else listOf(accent, MaterialTheme.colorScheme.tertiary)
    val running = active && rememberDecorativeMotionAllowed()
    val driftX = rememberDriftPhase(running, durationMillis, seed = 0.3f)
    val driftY = rememberDriftPhase(running, (durationMillis * 1.4f).toInt(), seed = 0.65f)
    val counterX = rememberDriftPhase(running, (durationMillis * 0.8f).toInt(), seed = 0.75f)
    val counterY = rememberDriftPhase(running, (durationMillis * 1.2f).toInt(), seed = 0.2f)
    Box(
        modifier = modifier
            .fillMaxSize()
            .drawBehind {
                if (size.minDimension <= 0f) return@drawBehind
                val radius = size.maxDimension * 0.72f
                drawRect(
                    Brush.radialGradient(
                        colors = listOf(washes[0].copy(alpha = 0.26f), Color.Transparent),
                        center = Offset(
                            x = size.width * (0.10f + 0.45f * driftX.value),
                            y = size.height * (0.12f + 0.34f * driftY.value),
                        ),
                        radius = radius,
                    ),
                )
                drawRect(
                    Brush.radialGradient(
                        colors = listOf(washes[1].copy(alpha = 0.20f), Color.Transparent),
                        center = Offset(
                            x = size.width * (0.85f - 0.40f * counterX.value),
                            y = size.height * (0.82f - 0.32f * counterY.value),
                        ),
                        radius = radius * 0.9f,
                    ),
                )
            },
    )
}

/** A card that catches the light where a finger lands on it. */
@Composable
fun SpotlightSurface(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(NuvioTokens.Radius.card),
    color: Color = Color.Unspecified,
    radius: Dp = 150.dp,
    content: @Composable BoxScope.() -> Unit,
) {
    val accent = if (color == Color.Unspecified) MaterialTheme.nuvio.colors.accent else color
    val stillFrames = !rememberDecorativeMotionAllowed()
    var press by remember { mutableStateOf<Offset?>(null) }
    val glow by animateFloatAsState(
        targetValue = if (press == null) 0f else 1f,
        animationSpec = tween(durationMillis = if (stillFrames) 0 else 220),
        label = "cinematicSpotlight",
    )
    Box(
        modifier = modifier
            .clip(shape)
            .pointerInput(Unit) {
                awaitPointerEventScope {
                    while (true) {
                        // Read the pointer, never consume it: a click, a long press or a scroll
                        // started on the card still reaches whatever handles it.
                        val change = awaitPointerEvent().changes.lastOrNull()
                        press = if (change != null && change.pressed) change.position else null
                    }
                }
            }
            .drawBehind {
                val position = press ?: return@drawBehind
                if (glow <= 0.02f) return@drawBehind
                val glowRadius = radius.toPx()
                drawCircle(
                    brush = Brush.radialGradient(
                        colors = listOf(accent.copy(alpha = 0.22f * glow), Color.Transparent),
                        center = position,
                        radius = glowRadius,
                    ),
                    radius = glowRadius,
                    center = position,
                )
            },
        content = content,
    )
}

/**
 * Texture may move only where the viewer asked for movement and where the screen is in front;
 * everything else draws its still frame.
 */
@Composable
private fun rememberDecorativeMotionAllowed(): Boolean =
    LocalScreenActive.current && !LocalReduceMotion.current

/** A phase running 0 → 1 and starting over, or [restingPhase] when the drawing may not move. */
@Composable
private fun rememberSweepPhase(
    running: Boolean,
    durationMillis: Int,
    restingPhase: Float,
): State<Float> {
    if (!running) return remember { mutableFloatStateOf(restingPhase) }
    val transition = rememberInfiniteTransition(label = "cinematicSweep")
    return transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = durationMillis, easing = LinearEasing),
        ),
        label = "cinematicSweepPhase",
    )
}

/** A phase running 0 → 1 → 0, so a wash of colour drifts back and forth instead of jumping. */
@Composable
private fun rememberDriftPhase(
    running: Boolean,
    durationMillis: Int,
    seed: Float,
): State<Float> {
    if (!running) return remember { mutableFloatStateOf(seed) }
    val transition = rememberInfiniteTransition(label = "cinematicDrift")
    return transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = durationMillis, easing = LinearEasing),
            repeatMode = RepeatMode.Reverse,
        ),
        label = "cinematicDriftPhase",
    )
}

private fun Outline.toBeamPath(): Path = when (this) {
    is Outline.Rectangle -> Path().apply { addRect(rect) }
    is Outline.Rounded -> Path().apply { addRoundRect(roundRect) }
    is Outline.Generic -> path
}
