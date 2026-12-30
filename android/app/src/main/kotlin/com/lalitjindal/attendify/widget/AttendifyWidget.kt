package com.lalitjindal.attendify.widget

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.widget.RemoteViews
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.AndroidRemoteViews
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.LinearProgressIndicator
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.lalitjindal.attendify.R
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

// ─── Data model ───────────────────────────────────────────────────────────────

data class ScheduleCard(
    val scheduleId: Int,
    val dayOfWeek: Int,
    val subjectName: String,
    val subjectColor: Int,
    val startTime: String,
    val endTime: String,
    val room: String?,
    val faculty: String?,
    val type: String,
    val attendanceStatus: String,
    val hasSubjectData: Boolean,
    val attendancePercent: Double,
    val goalPercent: Double,
)

data class WidgetData(
    val cards: List<ScheduleCard>,
    val hasAttendanceData: Boolean,
    val overallAttendance: String,
    val overallGoal: Double,
    val isAmoled: Boolean,
    val isDarkMode: Boolean,
)

data class CardSelection(
    val featured: ScheduleCard?,
    val isLive: Boolean,
    val statusLabel: String,
    val upNext: List<ScheduleCard>,
    val remainingAfter: Int, // -1 indicates next scheduled day
    val totalToday: Int,
)

// ─── Helpers ──────────────────────────────────────────────────────────────────

private fun parseWidgetData(json: String): WidgetData {
    return try {
        val obj = JSONObject(json)
        val updatedAtMs = obj.optLong("updatedAt", 0L)
        val isUpdatedToday = if (updatedAtMs > 0L) {
            val updatedCal = Calendar.getInstance().apply { timeInMillis = updatedAtMs }
            val todayCal = Calendar.getInstance()
            updatedCal.get(Calendar.YEAR) == todayCal.get(Calendar.YEAR) &&
                updatedCal.get(Calendar.DAY_OF_YEAR) == todayCal.get(Calendar.DAY_OF_YEAR)
        } else {
            false
        }
        val arr = obj.getJSONArray("cards")
        val cards = (0 until arr.length()).map { i ->
            val c = arr.getJSONObject(i)
            val rawStatus = c.optString("attendanceStatus", "pending")
            ScheduleCard(
                scheduleId = c.getInt("scheduleId"),
                dayOfWeek = c.getInt("dayOfWeek"),
                subjectName = c.getString("subjectName"),
                subjectColor = c.getInt("subjectColor"),
                startTime = c.getString("startTime"),
                endTime = c.getString("endTime"),
                room = if (c.isNull("room")) null else c.optString("room", "").ifBlank { null },
                faculty = if (c.isNull("faculty")) null else c.optString("faculty", "").ifBlank { null },
                type = c.optString("type", "lecture"),
                attendanceStatus = if (isUpdatedToday) rawStatus else "pending",
                hasSubjectData = c.optBoolean("hasSubjectData", true),
                attendancePercent = c.optString("attendancePercent", "0.0").toDoubleOrNull() ?: 0.0,
                goalPercent = c.optString("goalPercent", "75.0").toDoubleOrNull() ?: 75.0,
            )
        }
        val overallAttendance = obj.optString("overallAttendance", "0.0")
        val hasAttendanceData = obj.optBoolean(
            "hasAttendanceData",
            overallAttendance.isNotEmpty() && overallAttendance != "0.0",
        )
        val overallGoal = obj.optString("overallGoal", "75.0").toDoubleOrNull() ?: 75.0
        val isAmoled = obj.optBoolean("isAmoled", true)
        val isDarkMode = obj.optBoolean("isDarkMode", true)
        WidgetData(cards, hasAttendanceData, overallAttendance, overallGoal, isAmoled, isDarkMode)
    } catch (_: Exception) {
        WidgetData(emptyList(), false, "0.0", 75.0, true, true)
    }
}

/** Returns minutes since midnight for a "HH:mm" string, or 0 if malformed. */
private fun timeToMinutes(time: String): Int {
    val parts = time.split(":")
    if (parts.size < 2) return 0
    val h = parts[0].toIntOrNull() ?: return 0
    val m = parts[1].toIntOrNull() ?: return 0
    return h * 60 + m
}

/** Converts Java Calendar.DAY_OF_WEEK (1=Sun..7=Sat) to Dart's weekday (1=Mon..7=Sun). */
private fun getDartWeekday(calendarDay: Int): Int {
    return if (calendarDay == Calendar.SUNDAY) 7 else calendarDay - 1
}

private fun formatDuration(minutes: Int): String {
    return if (minutes < 60) {
        "${minutes}m"
    } else {
        val h = minutes / 60
        val m = minutes % 60
        if (m == 0) "${h}h" else "${h}h ${m}m"
    }
}

private fun dayShortName(dartDay: Int): String = when (dartDay) {
    1 -> "Mon"
    2 -> "Tue"
    3 -> "Wed"
    4 -> "Thu"
    5 -> "Fri"
    6 -> "Sat"
    else -> "Sun"
}

private fun selectCards(allCards: List<ScheduleCard>): CardSelection {
    if (allCards.isEmpty()) {
        return CardSelection(null, false, "", emptyList(), 0, 0)
    }

    val cal = Calendar.getInstance()
    val nowMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
    val todayDart = getDartWeekday(cal.get(Calendar.DAY_OF_WEEK))

    val todayCards = allCards
        .filter { it.dayOfWeek == todayDart }
        .sortedBy { timeToMinutes(it.startTime) }

    // 1. Live class right now
    val active = todayCards.firstOrNull { c ->
        val s = timeToMinutes(c.startTime)
        val e = timeToMinutes(c.endTime)
        s <= nowMinutes && nowMinutes < e
    }
    if (active != null) {
        val left = (timeToMinutes(active.endTime) - nowMinutes).coerceAtLeast(1)
        val upcoming = todayCards.filter { timeToMinutes(it.startTime) > nowMinutes }
        return CardSelection(
            featured = active,
            isLive = true,
            statusLabel = "Live now · ${formatDuration(left)} left",
            upNext = upcoming.take(2),
            remainingAfter = upcoming.size,
            totalToday = todayCards.size,
        )
    }

    // 2. Next upcoming class today
    val upcomingToday = todayCards.filter { timeToMinutes(it.startTime) > nowMinutes }
    if (upcomingToday.isNotEmpty()) {
        val next = upcomingToday.first()
        val wait = (timeToMinutes(next.startTime) - nowMinutes).coerceAtLeast(1)
        val rest = upcomingToday.drop(1)
        return CardSelection(
            featured = next,
            isLive = false,
            statusLabel = "Starts in ${formatDuration(wait)}",
            upNext = rest.take(2),
            remainingAfter = rest.size,
            totalToday = todayCards.size,
        )
    }

    // 3. Done for today — look ahead to next scheduled day
    for (offset in 1..7) {
        val nextDay = ((todayDart - 1 + offset) % 7) + 1
        val nextDayCards = allCards
            .filter { it.dayOfWeek == nextDay }
            .sortedBy { timeToMinutes(it.startTime) }
        if (nextDayCards.isNotEmpty()) {
            val dayLabel = if (offset == 1) "Tomorrow" else dayShortName(nextDay)
            return CardSelection(
                featured = nextDayCards.first(),
                isLive = false,
                statusLabel = "$dayLabel · ${nextDayCards.first().startTime}",
                upNext = nextDayCards.drop(1).take(2),
                remainingAfter = -1,
                totalToday = todayCards.size,
            )
        }
    }

    return CardSelection(null, false, "", emptyList(), 0, todayCards.size)
}

private fun formatClassMeta(card: ScheduleCard): String {
    val typeLabel = card.type.replaceFirstChar { it.uppercase() }
    val parts = mutableListOf(typeLabel)
    if (!card.room.isNullOrBlank()) parts.add(card.room)
    if (!card.faculty.isNullOrBlank()) parts.add(card.faculty)
    return parts.joinToString("  ·  ")
}

private fun statusLabel(status: String): String = when (status.lowercase()) {
    "present" -> "Present"
    "absent" -> "Absent"
    "medical" -> "Medical"
    "gt" -> "GT"
    "holiday" -> "Holiday"
    "exam" -> "Exam"
    else -> ""
}

// ─── Meridian Palette ─────────────────────────────────────────────────────────

private data class MeridianPalette(
    val bg: Color,
    val cardBg: Color,
    val liveCardBg: Color,
    val border: Color,
    val outerBorder: Color,
    val primary: Color,
    val primaryChipBg: Color,
    val text: Color,
    val subText: Color,
    val track: Color,
    val success: Color,
    val successBg: Color,
    val warning: Color,
    val warningBg: Color,
    val danger: Color,
    val dangerBg: Color,
)

private fun resolvePalette(isLight: Boolean, isAmoled: Boolean): MeridianPalette {
    return when {
        isLight -> MeridianPalette(
            bg = Color(0xFFF5F8F9),
            cardBg = Color(0xFFFFFFFF),
            liveCardBg = Color(0xFFECF2F3),
            border = Color(0xFFDCE7E9),
            outerBorder = Color(0xFFDCE7E9),
            primary = Color(0xFF0F6E7A),
            primaryChipBg = Color(0xFFCBECEF),
            text = Color(0xFF0E1B1E),
            subText = Color(0xFF4D6065),
            track = Color(0xFFD6E2E5),
            success = Color(0xFF14532D),
            successBg = Color(0xFFE3F1E7),
            warning = Color(0xFF9A5100),
            warningBg = Color(0xFFFDF2E0),
            danger = Color(0xFF991B1B),
            dangerBg = Color(0xFFFCE8E8),
        )
        isAmoled -> MeridianPalette(
            bg = Color(0xFF000000),
            cardBg = Color(0xFF0C0E12),
            liveCardBg = Color(0xFF13161C),
            border = Color(0xFF1E232D),
            outerBorder = Color(0xFF1E232D),
            primary = Color(0xFF5AD2DC),
            primaryChipBg = Color(0xFF004E57),
            text = Color(0xFFE6EAF0),
            subText = Color(0xFF949EAE),
            track = Color(0xFF232833),
            success = Color(0xFF2FB97B),
            successBg = Color(0xFF0D1F15),
            warning = Color(0xFFF6C26B),
            warningBg = Color(0xFF2B2214),
            danger = Color(0xFFE05252),
            dangerBg = Color(0xFF220F10),
        )
        else -> MeridianPalette(
            bg = Color(0xFF0E1116),
            cardBg = Color(0xFF141820),
            liveCardBg = Color(0xFF1B2029),
            border = Color(0xFF262D38),
            outerBorder = Color(0xFF262D38),
            primary = Color(0xFF5AD2DC),
            primaryChipBg = Color(0xFF004E57),
            text = Color(0xFFECEFF4),
            subText = Color(0xFF9AA4B2),
            track = Color(0xFF2A313E),
            success = Color(0xFF2FB97B),
            successBg = Color(0xFF0D1F15),
            warning = Color(0xFFF6C26B),
            warningBg = Color(0xFF2B2214),
            danger = Color(0xFFE05252),
            dangerBg = Color(0xFF220F10),
        )
    }
}

private fun semanticColor(percent: Double, goal: Double, palette: MeridianPalette): Color = when {
    percent >= goal -> palette.success
    percent >= goal * 0.9 -> palette.warning
    else -> palette.danger
}

private fun statusChipColors(status: String, palette: MeridianPalette): Pair<Color, Color> =
    when (status.lowercase()) {
        "present", "medical" -> Pair(palette.success, palette.successBg)
        "absent" -> Pair(palette.danger, palette.dangerBg)
        "gt", "holiday", "exam" -> Pair(palette.primary, palette.primaryChipBg)
        else -> Pair(palette.subText, palette.track)
    }

private fun renderAttendanceGaugeBitmap(
    percent: Double,
    goal: Double,
    hasData: Boolean,
    accentColor: Color,
    trackColor: Color,
    textColor: Color,
): Bitmap {
    val size = 144
    val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    val cx = size / 2f
    val cy = size / 2f
    val stroke = 11f
    val radius = (size - stroke * 2f) / 2f
    val oval = RectF(cx - radius, cy - radius, cx + radius, cy + radius)

    if (hasData) {
        val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(
                cx,
                cy,
                radius * 1.05f,
                intArrayOf(
                    accentColor.copy(alpha = 0.22f).toArgb(),
                    android.graphics.Color.TRANSPARENT,
                ),
                floatArrayOf(0.35f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawCircle(cx, cy, radius * 1.05f, glowPaint)
    }

    val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = stroke
        color = trackColor.toArgb()
        strokeCap = Paint.Cap.ROUND
    }
    canvas.drawArc(oval, 0f, 360f, false, trackPaint)

    if (hasData) {
        val sweep = (360f * (percent / 100.0).toFloat().coerceIn(0f, 1f))
        val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = stroke
            color = accentColor.toArgb()
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawArc(oval, -90f, sweep, false, arcPaint)
    }

    // Goal tick marker matching HeroHealthCard's _Gauge
    val goalRad = Math.toRadians((-90.0 + 360.0 * (goal / 100.0).coerceIn(0.0, 1.0)))
    val innerR = radius - stroke * 0.65f
    val outerR = radius + stroke * 0.65f
    val tickPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = 3.5f
        color = textColor.copy(alpha = 0.55f).toArgb()
        strokeCap = Paint.Cap.ROUND
    }
    canvas.drawLine(
        (cx + innerR * Math.cos(goalRad)).toFloat(),
        (cy + innerR * Math.sin(goalRad)).toFloat(),
        (cx + outerR * Math.cos(goalRad)).toFloat(),
        (cy + outerR * Math.sin(goalRad)).toFloat(),
        tickPaint,
    )

    val label = if (hasData) "${percent.toInt()}%" else "—"
    val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = textColor.toArgb()
        textSize = 32f
        typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
        textAlign = Paint.Align.CENTER
    }
    val textY = cy - (textPaint.descent() + textPaint.ascent()) / 2f
    canvas.drawText(label, cx, textY, textPaint)

    return bitmap
}

// ─── Widget ───────────────────────────────────────────────────────────────────

class AttendifyWidget : GlanceAppWidget() {

    override val sizeMode: SizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val prefs = context.getSharedPreferences(
            "HomeWidgetPreferences", Context.MODE_PRIVATE
        )
        val raw = prefs.getString("attendify_widget_data", null)
        val data = if (raw != null) {
            parseWidgetData(raw)
        } else {
            WidgetData(emptyList(), false, "0.0", 75.0, true, true)
        }
        val selection = selectCards(data.cards)
        val formatter = SimpleDateFormat("EEE, d MMM", Locale.getDefault())
        val dateFormatted = formatter.format(Calendar.getInstance().time)

        provideContent {
            GlanceTheme {
                WidgetContent(
                    context = context,
                    data = data,
                    dateFormatted = dateFormatted,
                    selection = selection,
                )
            }
        }
    }
}

@Composable
private fun WidgetContent(
    context: Context,
    data: WidgetData,
    dateFormatted: String,
    selection: CardSelection,
) {
    val isLight = !data.isDarkMode
    val isAmoled = data.isDarkMode && data.isAmoled
    val palette = resolvePalette(isLight, isAmoled)
    val size = LocalSize.current
    val isTall = size.height >= 195.dp && selection.upNext.isNotEmpty()

    Box(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(palette.outerBorder)
            .cornerRadius(22.dp)
            .padding(1.dp)
            .clickable(actionRunCallback<OpenAppCallback>())
    ) {
        Column(
            modifier = GlanceModifier
                .fillMaxSize()
                .background(palette.bg)
                .cornerRadius(21.dp)
                .padding(horizontal = 14.dp, vertical = 12.dp)
        ) {
            // ─── Header: Date + Refresh + Overall Gauge Pill ──────────────────
            Row(
                modifier = GlanceModifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = GlanceModifier.defaultWeight()
                ) {
                    Text(
                        text = dateFormatted,
                        style = TextStyle(
                            color = ColorProvider(palette.text),
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Bold,
                        ),
                        maxLines = 1,
                    )
                    Spacer(GlanceModifier.width(8.dp))
                    Box(
                        modifier = GlanceModifier
                            .background(palette.cardBg)
                            .cornerRadius(10.dp)
                            .padding(6.dp)
                            .clickable(actionRunCallback<RefreshWidgetAction>()),
                        contentAlignment = Alignment.Center,
                    ) {
                        Image(
                            provider = ImageProvider(R.drawable.ic_widget_refresh),
                            contentDescription = "Refresh widget",
                            modifier = GlanceModifier.size(14.dp),
                            colorFilter = ColorFilter.tint(ColorProvider(palette.subText)),
                        )
                    }
                }

                // Overall attendance capsule
                val overallVal = data.overallAttendance.toDoubleOrNull() ?: 0.0
                val overallColor = if (data.hasAttendanceData) {
                    semanticColor(overallVal, data.overallGoal, palette)
                } else {
                    palette.primary
                }
                val overallChipBg = when {
                    !data.hasAttendanceData -> palette.primaryChipBg
                    overallVal >= data.overallGoal -> palette.successBg
                    overallVal >= data.overallGoal * 0.9 -> palette.warningBg
                    else -> palette.dangerBg
                }

                Row(
                    modifier = GlanceModifier
                        .background(overallChipBg)
                        .cornerRadius(12.dp)
                        .padding(horizontal = 10.dp, vertical = 5.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = "Overall",
                        style = TextStyle(
                            color = ColorProvider(palette.subText),
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium,
                        )
                    )
                    Spacer(GlanceModifier.width(5.dp))
                    Text(
                        text = if (data.hasAttendanceData) "${data.overallAttendance}%" else "—",
                        style = TextStyle(
                            color = ColorProvider(overallColor),
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Bold,
                        )
                    )
                }
            }

            Spacer(GlanceModifier.height(10.dp))

            // ─── Main Content ─────────────────────────────────────────────────
            val card = selection.featured
            if (card == null) {
                Box(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight()
                        .background(palette.border)
                        .cornerRadius(18.dp)
                        .padding(1.dp)
                ) {
                    Box(
                        modifier = GlanceModifier
                            .fillMaxSize()
                            .background(palette.cardBg)
                            .cornerRadius(17.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text(
                                text = if (selection.totalToday == 0) "No classes scheduled" else "All done for today",
                                style = TextStyle(
                                    color = ColorProvider(palette.text),
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                )
                            )
                            Spacer(GlanceModifier.height(4.dp))
                            Text(
                                text = "Tap to open Attendify",
                                style = TextStyle(
                                    color = ColorProvider(palette.subText),
                                    fontSize = 11.sp,
                                )
                            )
                        }
                    }
                }
            } else {
                val attnColor = if (card.hasSubjectData) {
                    semanticColor(card.attendancePercent, card.goalPercent, palette)
                } else {
                    palette.primary
                }
                val cardBorder = if (selection.isLive) palette.primary else palette.border
                val cardSurface = if (selection.isLive) palette.liveCardBg else palette.cardBg
                val subjectDotColor = Color(card.subjectColor)

                Box(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight()
                        .background(cardBorder)
                        .cornerRadius(18.dp)
                        .padding(1.dp)
                ) {
                    Column(
                        modifier = GlanceModifier
                            .fillMaxSize()
                            .background(cardSurface)
                            .cornerRadius(17.dp)
                            .padding(horizontal = 13.dp, vertical = 11.dp)
                    ) {
                        // Top row: live pulse or subject dot + time + live/upcoming label + status pill
                        Row(
                            modifier = GlanceModifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            if (selection.isLive) {
                                AndroidRemoteViews(
                                    remoteViews = RemoteViews(
                                        context.packageName,
                                        R.layout.widget_live_dot,
                                    ),
                                    modifier = GlanceModifier.size(14.dp),
                                )
                                Spacer(GlanceModifier.width(5.dp))
                            } else {
                                Box(
                                    modifier = GlanceModifier
                                        .size(9.dp)
                                        .background(subjectDotColor)
                                        .cornerRadius(5.dp)
                                ) {}
                                Spacer(GlanceModifier.width(7.dp))
                            }
                            Text(
                                text = "${card.startTime} – ${card.endTime}",
                                style = TextStyle(
                                    color = ColorProvider(palette.subText),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Medium,
                                ),
                                maxLines = 1,
                            )
                            Spacer(GlanceModifier.width(6.dp))
                            Text(
                                text = "·  ${selection.statusLabel}",
                                style = TextStyle(
                                    color = ColorProvider(if (selection.isLive) palette.primary else palette.subText),
                                    fontSize = 11.sp,
                                    fontWeight = if (selection.isLive) FontWeight.Bold else FontWeight.Medium,
                                ),
                                maxLines = 1,
                                modifier = GlanceModifier.defaultWeight(),
                            )

                            val badgeText = statusLabel(card.attendanceStatus)
                            if (badgeText.isNotEmpty()) {
                                val (fg, bg) = statusChipColors(card.attendanceStatus, palette)
                                Spacer(GlanceModifier.width(6.dp))
                                Box(
                                    modifier = GlanceModifier
                                        .background(bg)
                                        .cornerRadius(8.dp)
                                        .padding(horizontal = 7.dp, vertical = 2.dp)
                                ) {
                                    Text(
                                        text = badgeText,
                                        style = TextStyle(
                                            color = ColorProvider(fg),
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                        )
                                    )
                                }
                            }
                        }

                        Spacer(GlanceModifier.height(6.dp))

                        // Subject info + Circular Gauge Ring
                        Row(
                            modifier = GlanceModifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(modifier = GlanceModifier.defaultWeight()) {
                                Text(
                                    text = card.subjectName,
                                    style = TextStyle(
                                        color = ColorProvider(palette.text),
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.Bold,
                                    ),
                                    maxLines = 1,
                                )
                                Spacer(GlanceModifier.height(2.dp))
                                Text(
                                    text = formatClassMeta(card),
                                    style = TextStyle(
                                        color = ColorProvider(palette.subText),
                                        fontSize = 11.sp,
                                    ),
                                    maxLines = 1,
                                )
                            }
                            Spacer(GlanceModifier.width(10.dp))
                            val gaugeBitmap = renderAttendanceGaugeBitmap(
                                percent = card.attendancePercent,
                                goal = card.goalPercent,
                                hasData = card.hasSubjectData,
                                accentColor = attnColor,
                                trackColor = palette.track,
                                textColor = palette.text,
                            )
                            Image(
                                provider = ImageProvider(gaugeBitmap),
                                contentDescription = "Subject attendance gauge",
                                modifier = GlanceModifier.size(44.dp),
                            )
                        }

                        Spacer(GlanceModifier.defaultWeight())

                        // Subject attendance + Goal
                        Row(
                            modifier = GlanceModifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = if (card.hasSubjectData) {
                                    "${card.attendancePercent.toInt()}% attended"
                                } else {
                                    "No records yet"
                                },
                                style = TextStyle(
                                    color = ColorProvider(if (card.hasSubjectData) palette.text else palette.subText),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                )
                            )
                            Spacer(GlanceModifier.defaultWeight())
                            Text(
                                text = "Goal ${card.goalPercent.toInt()}%",
                                style = TextStyle(
                                    color = ColorProvider(palette.subText),
                                    fontSize = 10.sp,
                                )
                            )
                        }

                        Spacer(GlanceModifier.height(5.dp))

                        val progressFraction = if (card.hasSubjectData) {
                            (card.attendancePercent / 100.0).toFloat().coerceIn(0f, 1f)
                        } else {
                            0f
                        }
                        LinearProgressIndicator(
                            progress = progressFraction,
                            modifier = GlanceModifier
                                .fillMaxWidth()
                                .height(4.dp)
                                .cornerRadius(2.dp),
                            color = ColorProvider(attnColor),
                            backgroundColor = ColorProvider(palette.track),
                        )
                    }
                }

                // ─── Tall Mode: Up Next List ──────────────────────────────────
                if (isTall) {
                    Spacer(GlanceModifier.height(8.dp))
                    selection.upNext.forEach { nextCard ->
                        Row(
                            modifier = GlanceModifier
                                .fillMaxWidth()
                                .padding(vertical = 3.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Box(
                                modifier = GlanceModifier
                                    .size(7.dp)
                                    .background(Color(nextCard.subjectColor))
                                    .cornerRadius(4.dp)
                            ) {}
                            Spacer(GlanceModifier.width(7.dp))
                            Text(
                                text = nextCard.subjectName,
                                style = TextStyle(
                                    color = ColorProvider(palette.text),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Medium,
                                ),
                                maxLines = 1,
                                modifier = GlanceModifier.defaultWeight(),
                            )
                            Spacer(GlanceModifier.width(8.dp))
                            Text(
                                text = "${nextCard.startTime} – ${nextCard.endTime}",
                                style = TextStyle(
                                    color = ColorProvider(palette.subText),
                                    fontSize = 10.sp,
                                )
                            )
                        }
                    }
                }

                // ─── Footer + Quick Mark Actions ──────────────────────────────
                Spacer(GlanceModifier.height(6.dp))
                val footerText = when {
                    selection.remainingAfter == -1 -> "Next scheduled day"
                    selection.remainingAfter == 0 -> "Last class today"
                    selection.remainingAfter == 1 -> "1 more class today"
                    else -> "${selection.remainingAfter} more classes today"
                }
                val canQuickMark = selection.remainingAfter != -1 &&
                    card.attendanceStatus.equals("pending", ignoreCase = true)

                Row(
                    modifier = GlanceModifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = footerText,
                        style = TextStyle(
                            color = ColorProvider(palette.subText),
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium,
                        ),
                        maxLines = 1,
                        modifier = GlanceModifier.defaultWeight(),
                    )
                    if (canQuickMark) {
                        Box(
                            modifier = GlanceModifier
                                .background(palette.successBg)
                                .cornerRadius(10.dp)
                                .padding(horizontal = 13.dp, vertical = 8.dp)
                                .clickable(
                                    actionRunCallback<MarkAttendanceAction>(
                                        actionParametersOf(
                                            MarkScheduleIdKey to card.scheduleId,
                                            MarkStatusKey to "present",
                                        )
                                    )
                                )
                        ) {
                            Text(
                                text = "Present",
                                style = TextStyle(
                                    color = ColorProvider(palette.success),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                )
                            )
                        }
                        Spacer(GlanceModifier.width(8.dp))
                        Box(
                            modifier = GlanceModifier
                                .background(palette.dangerBg)
                                .cornerRadius(10.dp)
                                .padding(horizontal = 13.dp, vertical = 8.dp)
                                .clickable(
                                    actionRunCallback<MarkAttendanceAction>(
                                        actionParametersOf(
                                            MarkScheduleIdKey to card.scheduleId,
                                            MarkStatusKey to "absent",
                                        )
                                    )
                                )
                        ) {
                            Text(
                                text = "Absent",
                                style = TextStyle(
                                    color = ColorProvider(palette.danger),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                )
                            )
                        }
                    }
                }
            }
        }
    }
}

// ─── Actions ──────────────────────────────────────────────────────────────────

class OpenAppCallback : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters,
    ) {
        val intent = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
        if (intent != null) context.startActivity(intent)
    }
}

private val MarkScheduleIdKey = ActionParameters.Key<Int>("scheduleId")
private val MarkStatusKey = ActionParameters.Key<String>("status")

class MarkAttendanceAction : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters,
    ) {
        val scheduleId = parameters[MarkScheduleIdKey] ?: return
        val status = parameters[MarkStatusKey] ?: return
        val pendingIntent = es.antonborri.home_widget.HomeWidgetBackgroundIntent.getBroadcast(
            context,
            android.net.Uri.parse("attendify://mark?scheduleId=$scheduleId&status=$status")
        )
        try {
            pendingIntent.send()
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}

class RefreshWidgetAction : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters,
    ) {
        val pendingIntent = es.antonborri.home_widget.HomeWidgetBackgroundIntent.getBroadcast(
            context,
            android.net.Uri.parse("attendify://refresh")
        )
        try {
            pendingIntent.send()
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
