package com.horizonlink.horizon_link

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.graphics.BitmapFactory
import android.graphics.Typeface
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.widget.LinearLayout
import android.widget.RelativeLayout
import android.widget.TextView
import com.mobile.auth.gatewayauth.AuthRegisterViewConfig
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.mobile.auth.gatewayauth.AuthUIConfig
import com.mobile.auth.gatewayauth.PhoneNumberAuthHelper
import com.mobile.auth.gatewayauth.TokenResultListener
import com.mobile.auth.gatewayauth.model.TokenRet
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Compiled only into the explicitly configured Android test build. */
class CarrierLogin(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "horizon_link/carrier")
    private val main = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null
    private var helper: PhoneNumberAuthHelper? = null

    private val miui = Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true)

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> result.success(BuildConfig.PNVS_SDK.isNotEmpty())
                "appSettings" -> result.success(runCatching {
                    activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", activity.packageName, null)))
                }.isSuccess)
                "authorize" -> {
                    val documents = listOf("用户协议", "隐私政策").associateWith { call.argument<String>(it).orEmpty() }
                    if (documents.values.any { it.isBlank() }) result.error("documents", null, null)
                    else authorize(result, documents, call.argument<Map<String, Number>>("style").orEmpty(),
                        call.argument<ByteArray>("brand"))
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun authorize(result: MethodChannel.Result, documents: Map<String, String>, style: Map<String, Number>, brand: ByteArray?) {
        if (BuildConfig.PNVS_SDK.isEmpty() || pending != null || activity.isFinishing || activity.isDestroyed) {
            result.error("busy", null, null)
            return
        }
        pending = result
        val listener = object : TokenResultListener {
            override fun onTokenSuccess(raw: String?) = receive(raw, true)
            override fun onTokenFailed(raw: String?) = receive(raw, false)
            private fun receive(raw: String?, success: Boolean) {
                main.post {
                    if (pending !== result) return@post
                    val data = runCatching { TokenRet.fromJson(raw.orEmpty()) }.getOrNull()
                    when (data?.code) {
                        "600001" -> Unit // Page shown, still awaiting explicit consent.
                        "600000" -> finish(if (success) data.token else null)
                        "700000" -> finish(null, "cancel")
                        "700001" -> finish(null, "switch")
                        else -> finish(null, "carrier-authorize", data?.code)
                    }
                }
            }
        }
        main.postDelayed({ if (pending === result) finish(null) }, 180_000)
        runCatching {
            val sdk = PhoneNumberAuthHelper.getInstance(activity, listener)
            helper = sdk
            sdk.prohibitUseUtdid()
            sdk.reporter.setLoggerEnable(false)
            sdk.setAuthListener(listener)
            sdk.setAuthSDKInfo(BuildConfig.PNVS_SDK)
            sdk.removeAuthRegisterViewConfig()
            val density = activity.resources.displayMetrics.density
            fun dp(value: Int) = (value * density).toInt()
            fun value(key: String) = style.getValue(key).toInt()
            val accent = value("accent")
            val surface = value("surface")
            val ink = value("ink")
            val muted = value("muted")
            val compact = value("height") < 545
            val top = ((value("height") - if (compact) 390 else 430) / 2).coerceIn(8, 180)
            val action = top + if (compact) 138 else 248
            val margin = maxOf(24, (value("width") - 410) / 2)
            fun register(name: String, view: View, root: Int = AuthRegisterViewConfig.RootViewId.ROOT_VIEW_ID_BODY) {
                sdk.addAuthRegistViewConfig(name, AuthRegisterViewConfig.Builder()
                    .setRootViewId(root).setView(view).build())
            }
            register("title", TextView(activity).apply {
                // Follow Flutter's selected theme even when the OS forces dark mode.
                if (Build.VERSION.SDK_INT >= 29) {
                    addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
                        override fun onViewAttachedToWindow(view: View) {
                            view.rootView.isForceDarkAllowed = false
                            view.removeOnAttachStateChangeListener(this)
                        }
                        override fun onViewDetachedFromWindow(view: View) = Unit
                    })
                }
                text = "本机号码登录"
                setTextColor(ink)
                textSize = 23f
                typeface = Typeface.DEFAULT_BOLD
                layoutParams = RelativeLayout.LayoutParams(-2, -2).apply {
                    addRule(RelativeLayout.CENTER_VERTICAL)
                    leftMargin = dp(76)
                }
            }, AuthRegisterViewConfig.RootViewId.ROOT_VIEW_ID_TITLE_BAR)
            val divider = LinearLayout(activity).apply {
                gravity = Gravity.CENTER_VERTICAL
                layoutParams = RelativeLayout.LayoutParams(-1, dp(22)).apply {
                    setMargins(dp(margin), dp(action + if (compact) 172 else 194), dp(margin), 0)
                }
            }
            fun line() = View(activity).apply {
                setBackgroundColor(value("divider"))
                layoutParams = LinearLayout.LayoutParams(0, dp(1), 1f)
            }
            divider.addView(line())
            divider.addView(TextView(activity).apply {
                text = "更多登录方式"
                setTextColor(ink)
                textSize = 12f
                setPadding(dp(16), 0, dp(16), 0)
            })
            divider.addView(line())
            register("alternatives", divider)
            documents.entries.forEachIndexed { index, (title, body) ->
                val link = TextView(activity).apply {
                    text = title
                    gravity = Gravity.CENTER
                    setTextColor(accent)
                    paint.isUnderlineText = true
                    layoutParams = RelativeLayout.LayoutParams(dp(84), dp(44)).apply {
                        addRule(RelativeLayout.CENTER_HORIZONTAL)
                        topMargin = dp(action + 114)
                    }
                    translationX = dp(44).toFloat() * (index * 2 - 1)
                }
                sdk.addAuthRegistViewConfig(title, AuthRegisterViewConfig.Builder()
                    .setView(link)
                    .setRootViewId(AuthRegisterViewConfig.RootViewId.ROOT_VIEW_ID_BODY)
                    .setCustomInterface { context ->
                        AlertDialog.Builder(context).setTitle(title).setMessage(body)
                            .setPositiveButton(android.R.string.ok, null).show()
                    }.build())
            }
            val logo = brand?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
            val config = AuthUIConfig.Builder()
                .setPageBackgroundDrawable(ColorDrawable(surface))
                .setStatusBarColor(surface).setBottomNavColor(surface)
                .setLightColor(android.graphics.Color.luminance(surface) > 0.5f)
                .setNavColor(surface).setNavText(" ")
                .setNavReturnImgDrawable(activity.getDrawable(R.drawable.hl_login_back)!!.mutate().apply { setTint(ink) })
                .setNavReturnImgWidth(24).setNavReturnImgHeight(24)
                .setPrivacyState(false)
                .setPrivacyBefore("首次登录自动注册。我已阅读并同意用户协议、隐私政策及")
                .setPrivacyOffsetY(action + 70).setPrivacyMargin(margin + 12)
                .setProtocolGravity(Gravity.START).setPrivacyTextSizeDp(12)
                .setAppPrivacyColor(muted, accent)
                .setSwitchAccHidden(false).setSwitchAccText("短信验证码登录")
                .setSwitchAccTextColor(accent).setSwitchAccTextSizeDp(14)
                .setSwitchOffsetY(action + if (compact) 202 else 228)
                .setSloganTextColor(muted).setSloganTextSizeDp(13)
                .setSloganOffsetY(action - 48)
                .setNumFieldOffsetY(action - 100).setNumberColor(ink)
                .setNumberSizeDp(30).setNumberTypeface(Typeface.DEFAULT_BOLD)
                .setLogBtnOffsetY(action).setLogBtnHeight(54).setLogBtnMarginLeftAndRight(margin)
                .setLogBtnTextColor(value("buttonInk")).setLogBtnTextSizeDp(14)
                .setLogBtnTypeface(Typeface.DEFAULT_BOLD)
                .setLogBtnBackgroundDrawable(GradientDrawable().apply {
                    cornerRadius = dp(18).toFloat()
                    setColor(accent)
                })
                .setLogBtnText("本机号码一键登录")
            if (logo != null) {
                config.setLogoImgDrawable(BitmapDrawable(activity.resources, logo))
                    .setLogoWidth(logo.width / 3).setLogoHeight(logo.height / 3).setLogoOffsetY(top)
            } else config.setLogoHidden(true)
            sdk.setAuthUIConfig(config.create())
            // A cached mask can survive a change to Xiaomi's operator-number
            // permission. Request fresh carrier data while the app is visible.
            if (miui) sdk.clearPreInfo()
            sdk.getLoginToken(activity, 10000)
        }.onFailure { finish(null) }
    }

    private fun finish(token: String?, reason: String = "unavailable", sdkCode: String? = null) {
        val result = pending ?: return
        pending = null
        main.removeCallbacksAndMessages(null)
        runCatching { helper?.setAuthListener(null) }
        runCatching { helper?.quitLoginPage() }
        runCatching { helper?.removeAuthRegisterViewConfig() }
        helper = null
        if (token.isNullOrBlank()) {
            result.error(reason, null, mapOf(
                "sdkCode" to sdkCode?.takeIf { it.matches(Regex("[0-9]{6}")) },
                "checkSettings" to (miui && sdkCode in setOf("600011", "600012", "600015"))
            ))
        } else result.success(token)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        finish(null, "cancel")
    }
}
