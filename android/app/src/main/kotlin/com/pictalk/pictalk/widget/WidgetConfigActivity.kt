package com.pictalk.pictalk.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.LinearLayout
import android.widget.RadioGroup
import android.widget.Spinner
import android.widget.TextView
import com.pictalk.pictalk.R
import org.json.JSONArray

/**
 * Native configuration screen shown when a PicTalk widget is added.
 *
 * Source selection is written to Supabase with the same RPC the Flutter screen
 * uses, and mirrored locally so the widget can repaint immediately.
 */
class WidgetConfigActivity : Activity() {

    private var appWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID
    private lateinit var store: WidgetStore
    private lateinit var sourceGroup: RadioGroup
    private lateinit var friendRow: LinearLayout
    private lateinit var groupRow: LinearLayout
    private lateinit var friendSpinner: Spinner
    private lateinit var groupSpinner: Spinner
    private lateinit var status: TextView
    private lateinit var saveButton: Button

    private val friends = mutableListOf<Option>()
    private val groups = mutableListOf<Option>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)

        appWidgetId = intent?.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        setContentView(R.layout.activity_widget_config)
        store = WidgetStore(this)

        sourceGroup = findViewById(R.id.config_source_group)
        friendRow = findViewById(R.id.config_friend_row)
        groupRow = findViewById(R.id.config_group_row)
        friendSpinner = findViewById(R.id.config_friend_spinner)
        groupSpinner = findViewById(R.id.config_group_spinner)
        status = findViewById(R.id.config_status)
        saveButton = findViewById(R.id.config_save)

        loadOptions()
        bindSpinners()
        bindInitialSelection()

        sourceGroup.setOnCheckedChangeListener { _, _ -> updateRows() }
        findViewById<Button>(R.id.config_cancel).setOnClickListener { finish() }
        saveButton.setOnClickListener { save() }

        val signedIn = WidgetSessionStore(this).hasSession()
        status.text = if (signedIn) {
            "The widget refreshes automatically and keeps the last photo offline."
        } else {
            "You can add the widget now and sign in to PicTalk afterwards."
        }
    }

    private fun loadOptions() {
        parseOptions(store.friendsJson()).forEach { friends.add(it) }
        parseOptions(store.groupsJson()).forEach { groups.add(it) }
    }

    private fun parseOptions(raw: String): List<Option> {
        val result = mutableListOf<Option>()
        try {
            val array = JSONArray(raw)
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val id = item.optString("id")
                if (id.isEmpty()) continue
                val name = item.optString("name")
                    .ifEmpty { item.optString("display_name") }
                    .ifEmpty { "PicTalk" }
                result.add(Option(id, name))
            }
        } catch (_: Throwable) {
            // No cached people yet; the save button explains what to do.
        }
        return result
    }

    private fun bindSpinners() {
        friendSpinner.adapter = adapter(friends.map { it.name })
        groupSpinner.adapter = adapter(groups.map { it.name })
    }

    private fun adapter(names: List<String>): ArrayAdapter<String> {
        return ArrayAdapter(
            this,
            android.R.layout.simple_spinner_item,
            names,
        ).apply {
            setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
        }
    }

    private fun bindInitialSelection() {
        when (store.source()) {
            "friend" -> {
                sourceGroup.check(R.id.config_source_friend)
                select(friendSpinner, friends, store.sourceId())
            }

            "group" -> {
                sourceGroup.check(R.id.config_source_group_radio)
                select(groupSpinner, groups, store.sourceId())
            }

            else -> sourceGroup.check(R.id.config_source_all)
        }
        updateRows()
    }

    private fun select(spinner: Spinner, options: List<Option>, id: String?) {
        if (id == null) return
        val index = options.indexOfFirst { it.id == id }
        if (index >= 0) spinner.setSelection(index)
    }

    private fun updateRows() {
        val checked = sourceGroup.checkedRadioButtonId
        friendRow.visibility =
            if (checked == R.id.config_source_friend) View.VISIBLE else View.GONE
        groupRow.visibility =
            if (checked == R.id.config_source_group_radio) View.VISIBLE else View.GONE
    }

    private fun save() {
        val source: String
        val selected: Option?
        when (sourceGroup.checkedRadioButtonId) {
            R.id.config_source_friend -> {
                source = "friend"
                selected = friends.getOrNull(friendSpinner.selectedItemPosition)
            }

            R.id.config_source_group_radio -> {
                source = "group"
                selected = groups.getOrNull(groupSpinner.selectedItemPosition)
            }

            else -> {
                source = "all"
                selected = null
            }
        }

        if (source != "all" && selected == null) {
            status.text = if (source == "friend") {
                "Add a friend in PicTalk, then reopen this screen."
            } else {
                "Create a private group in PicTalk, then reopen this screen."
            }
            return
        }

        val label = if (source == "all") {
            "All friends & groups"
        } else {
            selected?.name ?: "PicTalk"
        }

        saveButton.isEnabled = false
        store.savePreference(source, selected?.id, label)
        WidgetSyncWorker.enqueueNow(this)
        WidgetRenderer.updateAll(this)
        setResult(
            RESULT_OK,
            Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId),
        )
        finish()

        // Mirror the preference to Supabase when a session exists. The widget is
        // already usable offline, so this does not block adding it.
        val context = applicationContext
        Thread {
            try {
                val api = WidgetApi(context)
                val token = api.accessToken()
                val current = api.currentSession()
                if (token != null && current != null) {
                    api.savePreference(current, token, source, selected?.id)
                    WidgetSyncWorker.enqueueNow(context)
                }
            } catch (_: Throwable) {
                // The app will sync the preference next time it opens.
            }
        }.start()
    }

    private data class Option(val id: String, val name: String)
}
