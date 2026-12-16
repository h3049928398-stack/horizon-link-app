package com.horizonlink.horizon_link

import android.app.Activity
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.StateListDrawable
import android.util.TypedValue
import android.text.InputFilter
import android.text.InputType
import android.view.ContextThemeWrapper
import android.view.View
import android.view.WindowManager
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Space
import androidx.appcompat.app.AlertDialog
import androidx.core.graphics.ColorUtils
import androidx.core.widget.doAfterTextChanged
import com.google.android.material.R as MaterialR
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import com.google.android.material.progressindicator.CircularProgressIndicator
import com.google.android.material.slider.Slider
import com.google.android.material.textfield.TextInputEditText
import com.google.android.material.textfield.TextInputLayout
import com.google.android.material.textview.MaterialTextView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.Locale
import kotlin.math.roundToInt

private fun materialContext(context: Context, dark: Boolean) = ContextThemeWrapper(
    context, if (dark) MaterialR.style.Theme_Material3_Dark else MaterialR.style.Theme_Material3_Light
)

private fun Context.dp(value: Int) = (value * resources.displayMetrics.density).roundToInt()
private fun hex(rgb: Int) = String.format(Locale.ROOT, "#%06X", rgb)

internal class MaterialControls(private val activity: Activity, engine: FlutterEngine) {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "horizon_link/material_controls")
    private var active: AlertDialog? = null

    init {
        channel.setMethodCallHandler(::handle)
        engine.platformViewsController.registry.registerViewFactory(
            "horizon_link/material_progress", ProgressFactory()
        )
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        active?.dismiss()
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (activity.isFinishing || activity.isDestroyed || active != null) {
            result.success(null)
            return
        }
        val theme = materialContext(activity, call.argument<Boolean>("dark") == true)
        val accent = call.argument<Number>("accent")?.toInt() ?: Color.BLUE
        val accentText = call.argument<Number>("accentText")?.toInt() ?: accent
        val title = call.argument<String>("title").orEmpty()
        when (call.method) {
            "pickColor" -> openColorPicker(call, result, theme, title, accent, accentText)
            else -> result.notImplemented()
        }
    }

    private fun show(dialog: AlertDialog, result: MethodChannel.Result, answer: () -> Any?) {
        active = dialog
        dialog.setOnDismissListener {
            active = null
            result.success(answer())
        }
        dialog.show()
    }

    private fun openColorPicker(
        call: MethodCall,
        result: MethodChannel.Result,
        theme: Context,
        title: String,
        accent: Int,
        accentText: Int
    ) {
        val tint = ColorStateList.valueOf(accent)
        val labels = requireNotNull(call.argument<List<String>>("channels"))
        val presets = call.argument<List<Int>>("presets").orEmpty()
        var rgb = call.argument<Int>("initial") ?: presets.first()
        var updating = false
        var answer: Map<String, Int?>? = null

        val content = LinearLayout(theme).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(theme.dp(24), theme.dp(8), theme.dp(24), theme.dp(8))
            isFocusableInTouchMode = true
        }
        val scroll = ScrollView(theme).apply { addView(content) }
        val preview = View(theme).apply { importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO }
        content.addView(preview, -1, theme.dp(48))

        val input = TextInputLayout(theme).apply {
            hint = call.argument<String>("hexLabel")
            placeholderText = "#RRGGBB"
        }
        val code = TextInputEditText(input.context).apply {
            setSingleLine()
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            filters = arrayOf(InputFilter.LengthFilter(7))
        }
        input.addView(code)
        val sliders = mutableListOf<Pair<MaterialTextView, Slider>>()
        val swatches = mutableListOf<Pair<Int, ImageButton>>()
        val dialog = MaterialAlertDialogBuilder(theme)
            .setTitle(title)
            .setView(scroll)
            .setNegativeButton(call.argument<String>("cancel"), null)
            .setNeutralButton(call.argument<String>("reset")) { _, _ -> answer = mapOf("color" to null) }
            .setPositiveButton(call.argument<String>("apply")) { _, _ -> answer = mapOf("color" to rgb) }
            .create()
        dialog.window?.setSoftInputMode(
            WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN or WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE
        )

        fun refresh() {
            updating = true
            preview.background = GradientDrawable().apply {
                cornerRadius = theme.dp(12).toFloat()
                setColor(Color.BLACK or rgb)
            }
            sliders.forEachIndexed { index, (label, slider) ->
                val value = (rgb shr ((2 - index) * 8)) and 255
                label.text = "${labels[index]}: $value"
                slider.value = value.toFloat()
            }
            swatches.forEach { (value, button) -> button.isSelected = value == rgb }
            updating = false
        }

        fun select(value: Int) {
            rgb = value
            code.setText(hex(value))
            code.setSelection(code.length())
        }

        val swatchBackground = TypedValue()
        theme.theme.resolveAttribute(android.R.attr.selectableItemBackgroundBorderless, swatchBackground, true)
        for (row in presets.chunked(4)) {
            val line = LinearLayout(theme)
            for (value in row) {
                val color = Color.BLACK or value
                fun dot(selected: Boolean) = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setSize(theme.dp(24), theme.dp(24))
                    setColor(color)
                    if (selected) {
                        val border = if (ColorUtils.calculateLuminance(color) > .179) Color.BLACK else Color.WHITE
                        setStroke(theme.dp(2), border)
                    }
                }
                val swatch = ImageButton(theme).apply {
                    contentDescription = hex(value)
                    scaleType = ImageView.ScaleType.CENTER
                    setBackgroundResource(swatchBackground.resourceId)
                    setImageDrawable(StateListDrawable().apply {
                        addState(intArrayOf(android.R.attr.state_selected), dot(selected = true))
                        addState(intArrayOf(), dot(selected = false))
                    })
                    setOnClickListener { select(value) }
                }
                swatches.add(value to swatch)
                line.addView(swatch, LinearLayout.LayoutParams(0, theme.dp(48), 1f).apply {
                    marginEnd = theme.dp(4)
                })
            }
            repeat(4 - row.size) { line.addView(Space(theme), LinearLayout.LayoutParams(0, 1, 1f)) }
            content.addView(line)
        }
        content.addView(input, -1, -2)
        labels.forEachIndexed { index, name ->
            val label = MaterialTextView(theme)
            val slider = Slider(theme).apply {
                contentDescription = name
                valueTo = 255f
                stepSize = 1f
                isTickVisible = false
                thumbTintList = tint
                trackActiveTintList = tint
                addOnChangeListener { _, value, fromUser ->
                    if (fromUser && !updating) {
                        val shift = (2 - index) * 8
                        select((rgb and (255 shl shift).inv()) or (value.roundToInt() shl shift))
                    }
                }
            }
            sliders.add(label to slider)
            content.addView(label, -1, -2)
            content.addView(slider, -1, -2)
        }
        code.setText(hex(rgb))
        code.doAfterTextChanged { text ->
            val value = text.toString().trim().removePrefix("#")
            val valid = value.length == 6 && value.all { it in "0123456789abcdefABCDEF" }
            input.error = if (valid) null else call.argument<String>("invalidHex")
            dialog.getButton(AlertDialog.BUTTON_POSITIVE)?.isEnabled = valid
            if (valid) {
                rgb = value.toInt(16)
                refresh()
            }
        }
        refresh()
        content.requestFocus()
        show(dialog, result) { answer }
        for (action in listOf(AlertDialog.BUTTON_NEGATIVE, AlertDialog.BUTTON_NEUTRAL, AlertDialog.BUTTON_POSITIVE)) {
            dialog.getButton(action).setTextColor(
                ColorStateList(arrayOf(intArrayOf(-android.R.attr.state_enabled), intArrayOf()),
                    intArrayOf(ColorUtils.setAlphaComponent(accentText, 97), accentText))
            )
        }
    }
}

private class ProgressFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val settings = args as Map<*, *>
        val progress = CircularProgressIndicator(materialContext(context, settings["dark"] == true)).apply {
            indicatorSize = context.dp((settings["size"] as Int) - 4)
            indicatorInset = 0
            trackThickness = context.dp(3)
            setIndicatorColor((settings["accent"] as Number).toInt())
            isIndeterminate = true
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        return object : PlatformView {
            override fun getView() = progress
            override fun dispose() { progress.hide() }
        }
    }
}
