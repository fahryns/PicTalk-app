package com.pictalk.pictalk

import android.content.Intent
import android.os.Bundle
import com.pictalk.pictalk.widget.WidgetActions
import com.pictalk.pictalk.widget.WidgetRenderer
import com.pictalk.pictalk.widget.WidgetSessionStore
import com.pictalk.pictalk.widget.WidgetStore
import com.pictalk.pictalk.widget.WidgetSyncResult
import com.pictalk.pictalk.widget.WidgetSyncWorker
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

class MainActivity : FlutterActivity() {

    private var channel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WidgetSyncWorker.schedulePeriodic(this)
        captureRoute(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val route = intent.getStringExtra(WidgetActions.EXTRA_ROUTE)
        if (!route.isNullOrEmpty()) {
            val activeChannel = channel
            if (activeChannel != null) {
                // The Flutter engine is already alive: navigate immediately.
                activeChannel.invokeMethod("openRoute", route)
            } else {
                WidgetStore(this).setPendingRoute(route)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = methodChannel
        methodChannel.setMethodCallHandler(::handleMethodCall)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "syncSession" -> {
                    val expiresAt =
                        (call.argument<Any>("expiresAt") as? Number)?.toLong() ?: 0L
                    WidgetSessionStore(this).save(
                        accessToken = call.argument<String>("accessToken").orEmpty(),
                        refreshToken = call.argument<String>("refreshToken").orEmpty(),
                        expiresAt = expiresAt,
                        userId = call.argument<String>("userId").orEmpty(),
                        supabaseUrl = call.argument<String>("supabaseUrl").orEmpty(),
                        anonKey = call.argument<String>("anonKey").orEmpty(),
                    )
                    WidgetSyncWorker.enqueueNow(this)
                    result.success(null)
                }

                "syncWidgetData" -> {
                    WidgetStore(this).saveFriendsAndGroups(
                        friendsJson = toJsonArray(call.argument<Any>("friends")),
                        groupsJson = toJsonArray(call.argument<Any>("groups")),
                        source = call.argument<String>("source").orEmpty().ifEmpty { "all" },
                        sourceId = call.argument<String>("sourceId"),
                        sourceLabel = call.argument<String>("sourceLabel"),
                    )
                    result.success(null)
                }

                "clearSession" -> {
                    WidgetSessionStore(this).clear()
                    WidgetStore(this).clearUserData()
                    File(filesDir, "widget_thumbs").deleteRecursively()
                    WidgetRenderer.updateAll(this)
                    result.success(null)
                }

                "refreshWidget" -> {
                    val appContext = applicationContext
                    Thread {
                        val sync = try {
                            WidgetSyncWorker.performSync(appContext)
                        } catch (error: Throwable) {
                            WidgetSyncResult(
                                ok = false,
                                message = error.message ?: "Could not refresh the widget",
                                hasPhoto = false,
                                sourceLabel = null,
                            )
                        }
                        runOnUiThread {
                            result.success(
                                mapOf(
                                    "ok" to sync.ok,
                                    "message" to sync.message,
                                    "hasPhoto" to sync.hasPhoto,
                                    "sourceLabel" to sync.sourceLabel,
                                ),
                            )
                        }
                    }.start()
                }

                "consumeLaunchRoute" -> {
                    result.success(WidgetStore(this).consumePendingRoute())
                }

                "nativeSession" -> {
                    val session = WidgetSessionStore(this).load()
                    result.success(
                        session?.let {
                            mapOf(
                                "accessToken" to it.accessToken,
                                "refreshToken" to it.refreshToken,
                                "expiresAt" to it.expiresAt,
                                "userId" to it.userId,
                                "updatedAt" to it.updatedAt,
                            )
                        },
                    )
                }

                else -> result.notImplemented()
            }
        } catch (error: Throwable) {
            result.error("widget_error", error.message, null)
        }
    }

    private fun captureRoute(intent: Intent?) {
        val route = intent?.getStringExtra(WidgetActions.EXTRA_ROUTE)
        if (!route.isNullOrEmpty()) {
            WidgetStore(this).setPendingRoute(route)
        }
    }

    /** Converts the List<Map<String, Object?>> sent by Flutter to JSON. */
    private fun toJsonArray(value: Any?): String {
        val list = value as? List<*> ?: return "[]"
        val array = JSONArray()
        for (item in list) {
            val map = item as? Map<*, *> ?: continue
            val json = JSONObject()
            for ((key, entry) in map) {
                if (key is String) {
                    json.put(key, entry ?: JSONObject.NULL)
                }
            }
            array.put(json)
        }
        return array.toString()
    }

    private companion object {
        const val CHANNEL = "pictalk/native"
    }
}
