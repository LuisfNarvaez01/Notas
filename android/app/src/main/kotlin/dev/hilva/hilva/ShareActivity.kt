package dev.hilva.hilva

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.Editable
import android.text.TextWatcher
import android.view.View
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

class ShareActivity : Activity() {
    private var sharedText: String = ""
    private var detectedUrl: String? = null
    private var selectedProjectId: String? = null
    private val imagePaths = arrayListOf<String>()
    private val handler = Handler(Looper.getMainLooper())
    private var countdown = 4
    private var autoSavePaused = false
    private var savedOrClosed = false

    private lateinit var extraInput: EditText
    private lateinit var saveBtn: Button
    private lateinit var projectsRow: LinearLayout

    private val countdownTick = object : Runnable {
        override fun run() {
            if (autoSavePaused || savedOrClosed) return
            if (countdown <= 0) {
                commitCapture(openApp = false)
                return
            }
            saveBtn.text = "Guardar (${countdown}s)"
            countdown -= 1
            handler.postDelayed(this, 1000)
        }
    }

    @Suppress("DEPRECATION")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_share_overlay)

        val backdrop = findViewById<View>(R.id.share_backdrop)
        val badge = findViewById<TextView>(R.id.share_platform_badge)
        val preview = findViewById<TextView>(R.id.share_preview)
        projectsRow = findViewById(R.id.share_projects_row)
        extraInput = findViewById(R.id.share_extra_note)
        val cancelBtn = findViewById<Button>(R.id.share_btn_cancel)
        val openBtn = findViewById<Button>(R.id.share_btn_open)
        saveBtn = findViewById(R.id.share_btn_save)

        sharedText = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.trim() ?: ""
        val subject = intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT)?.toString()?.trim() ?: ""
        if (sharedText.isEmpty() && subject.isNotEmpty()) {
            sharedText = subject
        } else if (subject.isNotEmpty() && !sharedText.contains(subject)) {
            sharedText = "$subject\n$sharedText"
        }

        detectedUrl = extractUrl(sharedText)
        val uris = if (intent.action == Intent.ACTION_SEND_MULTIPLE)
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: arrayListOf()
        else arrayListOf<Uri>().apply { intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)?.let { add(it) } }

        for (uri in uris.take(12)) {
            copySharedImage(uri)?.let { imagePaths.add(it) }
        }

        if (sharedText.isEmpty() && imagePaths.isEmpty()) {
            finish()
            return
        }

        badge.text = detectPlatformLabel(detectedUrl, imagePaths.isNotEmpty())
        preview.text = when {
            sharedText.isNotEmpty() -> sharedText
            imagePaths.size == 1 -> "1 imagen compartida"
            else -> "${imagePaths.size} imágenes compartidas"
        }

        loadProjectChips()

        extraInput.setOnFocusChangeListener { _, hasFocus ->
            if (hasFocus) pauseAutoSave()
        }
        extraInput.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {
                if (!s.isNullOrEmpty()) pauseAutoSave()
            }
            override fun afterTextChanged(s: Editable?) {}
        })

        backdrop.setOnClickListener {
            cleanupUnsavedImages()
            savedOrClosed = true
            handler.removeCallbacks(countdownTick)
            finish()
        }
        cancelBtn.setOnClickListener {
            cleanupUnsavedImages()
            savedOrClosed = true
            handler.removeCallbacks(countdownTick)
            finish()
        }
        openBtn.setOnClickListener { commitCapture(openApp = true) }
        saveBtn.setOnClickListener { commitCapture(openApp = false) }

        handler.post(countdownTick)
    }

    override fun onDestroy() {
        handler.removeCallbacks(countdownTick)
        if (!savedOrClosed) {
            cleanupUnsavedImages()
        }
        super.onDestroy()
    }

    private fun pauseAutoSave() {
        if (autoSavePaused) return
        autoSavePaused = true
        handler.removeCallbacks(countdownTick)
        saveBtn.text = "Guardar"
    }

    private fun loadProjectChips() {
        val projects = mutableListOf<Pair<String?, String>>(null to "Sin proyecto")
        try {
            val cache = File(filesDir, "hilva/projects_cache.json")
            if (cache.isFile) {
                val arr = JSONArray(cache.readText())
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    val id = obj.optString("id")
                    val title = obj.optString("title")
                    if (id.isNotEmpty() && title.isNotEmpty()) {
                        projects.add(id to title)
                    }
                }
            }
        } catch (_: Exception) {}

        val density = resources.displayMetrics.density
        val padH = (14 * density).toInt()
        val padV = (7 * density).toInt()
        val marginEnd = (8 * density).toInt()

        fun refreshChips() {
            for (i in 0 until projectsRow.childCount) {
                val chip = projectsRow.getChildAt(i) as TextView
                val chipId = chip.tag as String?
                val selected = chipId == selectedProjectId
                chip.setBackgroundResource(if (selected) R.drawable.share_chip_selected_bg else R.drawable.share_chip_bg)
                chip.setTextColor(if (selected) Color.WHITE else resources.getColor(R.color.hilva_widget_text, theme))
            }
        }

        for ((id, name) in projects) {
            val chip = TextView(this).apply {
                tag = id
                text = name
                textSize = 12.5f
                setPadding(padH, padV, padH, padV)
                val lp = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                )
                lp.marginEnd = marginEnd
                layoutParams = lp
                setOnClickListener {
                    pauseAutoSave()
                    selectedProjectId = id
                    refreshChips()
                }
            }
            projectsRow.addView(chip)
        }
        refreshChips()
    }

    private fun commitCapture(openApp: Boolean) {
        if (savedOrClosed) return
        savedOrClosed = true
        handler.removeCallbacks(countdownTick)

        val extra = extraInput.text.toString().trim()
        val fullBody = listOf(sharedText, extra).filter { it.isNotEmpty() }.joinToString("\n\n")
        val title = when {
            extra.isNotEmpty() -> extra.lineSequence().first().take(80)
            sharedText.isNotEmpty() -> sharedText.lineSequence().first().take(80)
            else -> "Imagen compartida"
        }

        try {
            val queueDir = File(filesDir, "hilva/inbox_queue").apply { mkdirs() }
            val id = "${System.currentTimeMillis()}-${UUID.randomUUID()}"
            val payload = JSONObject().apply {
                put("title", title)
                put("body", fullBody)
                put("projectId", selectedProjectId ?: "")
                put("isLink", detectedUrl != null)
                if (detectedUrl != null) put("url", detectedUrl)
                put("attachments", JSONArray(imagePaths))
            }
            val tmp = File(queueDir, "$id.tmp")
            val target = File(queueDir, "$id.json")
            tmp.writeText(payload.toString())
            tmp.renameTo(target)

            CaptureWidget.incrementCount(this)
            MainActivity.notifyInboxUpdated()

            if (openApp) {
                startActivity(
                    Intent(this, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                )
            } else {
                Toast.makeText(this, "Guardado en Hilva", Toast.LENGTH_SHORT).show()
            }
        } catch (_: Exception) {
            Toast.makeText(this, "No se pudo guardar", Toast.LENGTH_SHORT).show()
        }
        finish()
    }

    private fun cleanupUnsavedImages() {
        for (path in imagePaths) {
            try { File(path).delete() } catch (_: Exception) {}
        }
    }

    private fun copySharedImage(uri: Uri): String? {
        var file: File? = null
        return try {
            val mime = contentResolver.getType(uri) ?: return null
            if (!mime.startsWith("image/")) return null
            val suffix = when (mime) {
                "image/png" -> "png"
                "image/webp" -> "webp"
                "image/gif" -> "gif"
                else -> "jpg"
            }
            val dir = File(filesDir, "shared").apply { mkdirs() }
            val target = File(dir, "${UUID.randomUUID()}.$suffix")
            file = target
            contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use { output ->
                    val buffer = ByteArray(8192)
                    var total = 0
                    while (true) {
                        val size = input.read(buffer)
                        if (size < 0) break
                        total += size
                        require(total <= 25 * 1024 * 1024)
                        output.write(buffer, 0, size)
                    }
                }
            } ?: return null
            target.absolutePath
        } catch (_: Exception) {
            file?.delete()
            null
        }
    }

    private fun extractUrl(text: String): String? {
        val regex = Regex("""https?://[^\s<>\])"']+""", RegexOption.IGNORE_CASE)
        var url = regex.find(text)?.value ?: return null
        while (url.isNotEmpty() && ".,;:!?".contains(url.last())) {
            url = url.dropLast(1)
        }
        return url
    }

    private fun detectPlatformLabel(url: String?, hasImages: Boolean): String {
        if (url != null) {
            val host = try { Uri.parse(url).host?.lowercase() ?: "" } catch (_: Exception) { "" }
            return when {
                host.contains("tiktok.com") -> "TikTok"
                host.contains("instagram.com") || host.contains("instagr.am") -> "Instagram"
                host.contains("facebook.com") || host.contains("fb.watch") || host == "fb.com" || host.endsWith(".fb.com") -> "Facebook"
                host.contains("youtube.com") || host.contains("youtu.be") -> "YouTube"
                host == "x.com" || host.endsWith(".x.com") || host.contains("twitter.com") -> "X"
                host.contains("github.com") -> "GitHub"
                else -> "Enlace"
            }
        }
        return if (hasImages) "Imagen" else "Nota"
    }
}
