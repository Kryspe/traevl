package io.github.kryspe.traevl

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** The same colours as on the desktop. */
class Colors(val bg: Color, val surface: Color, val raised: Color, val pressed: Color, val text: Color, val soft: Color, val faint: Color, val line: Color, val accent: Color, val onAccent: Color, val bad: Color)
private val black = Colors(Color.Black, Color(0xff071614), Color(0xff0d2421), Color(0xff143531), Color(0xffe4fff8), Color(0xffa9dccf), Color(0xff74b3a5), Color(0xff0c3a36), Color(0xff5fe0c0), Color(0xff001a14), Color(0xfff07070))
private val light = Colors(Color(0xfff4fbf9), Color(0xffe6f4f0), Color(0xffd9ece7), Color(0xffc9e2db), Color(0xff06211c), Color(0xff27493f), Color(0xff44665c), Color(0xffcbe3dc), Color(0xff086354), Color.White, Color(0xffb3261e))
val LocalColors = staticCompositionLocalOf { black }
val c @Composable get() = LocalColors.current
@Composable fun isDark() = when (Store.look) { "Light" -> false; "Like the phone" -> isSystemInDarkTheme(); else -> true }
@Composable fun Look(content: @Composable () -> Unit) = CompositionLocalProvider(LocalColors provides if (isDark()) black else light, content = content)

private fun icon(path: String) = lazy {
    ImageVector.Builder(defaultWidth = 24.dp, defaultHeight = 24.dp, viewportWidth = 24f, viewportHeight = 24f)
        .addPath(addPathNodes(path), stroke = SolidColor(Color.White), strokeLineWidth = 1.8f, strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round).build()
}
object Icons {
    val back by icon("M15 5L8 12L15 19")
    val forward by icon("M9 5L16 12L9 19")
    val reload by icon("M19.5 12A7.5 7.5 0 1 1 17 6.4M17.5 2.8V6.8H13.5")
    val close by icon("M6 6L18 18M18 6L6 18")
    val more by icon("M5 7H19M5 12H19M5 17H19")
    val plus by icon("M12 5V19M5 12H19")
    val star by icon("M12 4L14.5 9.2L20.2 10L16.1 14L17.1 19.7L12 17L6.9 19.7L7.9 14L3.8 10L9.5 9.2Z")
    val share by icon("M12 15V4M8 7.5L12 3.5L16 7.5M6 12V19.5H18V12")
    val find by icon("M10.5 17A6.5 6.5 0 1 0 10.5 4A6.5 6.5 0 1 0 10.5 17M15.5 15.5L20 20")
    val shield by icon("M12 3.5L19 6V11.5C19 16 16 19 12 20.5C8 19 5 16 5 11.5V6Z")
    val ask by icon("M5 5H19V16H12L8 20V16H5Z")
    val screen by icon("M4 5H20V16H4ZM9 20H15")
    val clock by icon("M12 20A8 8 0 1 0 12 4A8 8 0 1 0 12 20M12 8V12.5L15 14")
    val gear by icon("M5 7H13M17 7H19M5 17H7M11 17H19M15 9.2A2.2 2.2 0 1 0 15 4.8A2.2 2.2 0 1 0 15 9.2M9 19.2A2.2 2.2 0 1 0 9 14.8A2.2 2.2 0 1 0 9 19.2")
    val mask by icon("M4 10H20C20 14 18.5 16 16 16C13.8 16 13.4 14 12 14C10.6 14 10.2 16 8 16C5.5 16 4 14 4 10M7 10L8.5 5H15.5L17 10")
    val up by icon("M12 19V5M6 11L12 5L18 11")
    val stop by icon("M7 7H17V17H7Z")
    val bookmark by icon("M7 4H17V20L12 16L7 20Z")
}

@Composable fun Words(text: String, modifier: Modifier = Modifier, size: Int = 16, color: Color = c.text, bold: Boolean = false, lines: Int = Int.MAX_VALUE) =
    Text(text, modifier, color = color, fontSize = size.sp, lineHeight = (size * 1.4).sp, fontWeight = if (bold) FontWeight.SemiBold else FontWeight.Normal, maxLines = lines, overflow = TextOverflow.Ellipsis)

@Composable fun IconButton(image: ImageVector, name: String, modifier: Modifier = Modifier, on: Boolean = true, color: Color = c.text, click: () -> Unit) =
    Box(modifier.size(48.dp).clip(RoundedCornerShape(12.dp)).clickable(enabled = on, role = Role.Button, onClick = click).semantics { contentDescription = name }.alpha(if (on) 1f else 0.35f), Alignment.Center) { Icon(image, null, Modifier.size(22.dp), tint = color) }

@Composable fun Push(text: String, modifier: Modifier = Modifier, strong: Boolean = false, on: Boolean = true, click: () -> Unit) =
    Box(modifier.heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp)).background(if (strong) c.accent else c.raised).clickable(enabled = on, role = Role.Button, onClick = click).padding(horizontal = 18.dp, vertical = 12.dp).alpha(if (on) 1f else 0.5f), Alignment.Center) { Words(text, color = if (strong) c.onAccent else c.text, bold = strong) }

/** A line in a list: an icon, a name, a smaller line under it and something at the end. */
@Composable fun Line(name: String, under: String = "", image: ImageVector? = null, end: @Composable () -> Unit = {}, on: Boolean = true, toggled: Boolean? = null, click: () -> Unit) =
    Row(Modifier.fillMaxWidth().heightIn(min = 54.dp).then(if (toggled == null) Modifier.clickable(enabled = on, role = Role.Button, onClick = click) else Modifier.toggleable(toggled, role = Role.Switch) { click() }).padding(horizontal = 20.dp, vertical = 8.dp).alpha(if (on) 1f else 0.4f), verticalAlignment = Alignment.CenterVertically) {
        if (image != null) { Icon(image, null, Modifier.size(21.dp), tint = c.accent); Spacer(Modifier.width(18.dp)) }
        Column(Modifier.weight(1f)) { Words(name, lines = 2); if (under.isNotEmpty()) Words(under, size = 13, color = c.faint, lines = 2) }
        end()
    }
@Composable fun Toggle(name: String, under: String, on: Boolean, change: (Boolean) -> Unit) = Line(name, under, end = {
    Switch(on, null, colors = SwitchDefaults.colors(checkedTrackColor = c.accent, checkedThumbColor = c.onAccent, uncheckedTrackColor = c.raised, uncheckedThumbColor = c.faint, uncheckedBorderColor = c.faint))
}, toggled = on) { change(!on) }
@Composable fun Title(text: String) = Words(text, Modifier.padding(start = 20.dp, end = 20.dp, top = 22.dp, bottom = 6.dp), 14, c.accent, true)

@Composable fun Field(value: String, change: (String) -> Unit, hint: String, modifier: Modifier = Modifier, options: KeyboardOptions = KeyboardOptions.Default, actions: KeyboardActions = KeyboardActions.Default, secret: Boolean = false, lines: Int = 1) =
    BasicTextField(value, change, modifier.heightIn(min = 48.dp).clip(RoundedCornerShape(14.dp)).background(c.raised).padding(horizontal = 16.dp, vertical = 13.dp).semantics { if (value.isEmpty()) contentDescription = hint },       // it would hide what was written from a screen reader
        textStyle = TextStyle(c.text, 16.sp), cursorBrush = SolidColor(c.accent), singleLine = lines == 1, maxLines = lines, keyboardOptions = options, keyboardActions = actions,
        visualTransformation = if (secret) androidx.compose.ui.text.input.PasswordVisualTransformation() else androidx.compose.ui.text.input.VisualTransformation.None,
        decorationBox = { inner -> Box { if (value.isEmpty()) Words(hint, color = c.faint, lines = 1); inner() } })

/** Something that comes up from the bottom, over the page. */
@Composable fun Panel(close: () -> Unit, full: Boolean = false, title: String = "", content: @Composable ColumnScope.() -> Unit) = Box(Modifier.fillMaxSize()) {
    Box(Modifier.fillMaxSize().background(Color(0x99000000)).clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = close))
    Column(Modifier.align(Alignment.BottomCenter).fillMaxWidth().then(if (full) Modifier.fillMaxHeight() else Modifier.padding(top = 60.dp)).clip(if (full) RoundedCornerShape(0.dp) else RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp))
        .background(c.surface).clickable(remember { MutableInteractionSource() }, null) {}.windowInsetsPadding(WindowInsets.safeDrawing.only(if (full) WindowInsetsSides.Vertical + WindowInsetsSides.Horizontal else WindowInsetsSides.Bottom + WindowInsetsSides.Horizontal))) {
        if (title.isNotEmpty()) Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 6.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically) { Words(title, Modifier.weight(1f), 20, bold = true); IconButton(Icons.close, "Close", click = close) }
        content()
    }
}

/** The few signs that the AI is told to use: ## titles, - lists, **bold** and __underline__. */
fun rich(text: String, strong: Color): AnnotatedString = buildAnnotatedString {
    text.trim().lines().forEachIndexed { i, raw ->
        if (i > 0) append("\n")
        val title = Regex("^#{1,4} +").find(raw)
        val line = if (title != null) raw.substring(title.value.length) else raw.replace(Regex("^(\\s*)[-*] +"), "$1•  ")
        fun parts() {
            var from = 0
            for (m in Regex("""\*\*(.+?)\*\*|__(.+?)__""").findAll(line)) {
                append(line.substring(from, m.range.first))
                if (m.groupValues[1].isNotEmpty()) withStyle(SpanStyle(strong, fontWeight = FontWeight.Bold)) { append(m.groupValues[1]) } else withStyle(SpanStyle(textDecoration = TextDecoration.Underline)) { append(m.groupValues[2]) }
                from = m.range.last + 1
            }
            append(line.substring(from))
        }
        if (title != null) withStyle(SpanStyle(fontWeight = FontWeight.Bold, fontSize = 18.sp)) { parts() } else parts()
    }
}
