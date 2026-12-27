package com.nartsana.open_walk

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice as SystemVoice
import android.util.Log
import java.util.Locale

/**
 * Speaks with the voices of the phone, using only those that work offline. A
 * phone may have several speech programs, and the main one does not always know
 * the needed language, so all of them are tried.
 */
class Voice(private val context: Context) {
    /** [state] is "ok", "download" (the voice must be downloaded) or "none". */
    class Status(val state: String, val engine: String?)

    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    /** Speech programs that have a voice, by language. */
    private val found = mutableMapOf<String, TextToSpeech>()
    private var focus: AudioFocusRequest? = null
    private var number = 0

    // Requests run one after another, so phrases keep their order.
    private val queue = ArrayDeque<(() -> Unit) -> Unit>()
    private var running = false

    /** Reports false if nothing was said. */
    fun speak(text: String, language: String, done: (Boolean) -> Unit) = enqueue { next ->
        find(language) { _, tts ->
            var said = false
            if (tts != null) {
                takeFocus()
                said = tts.speak(text, TextToSpeech.QUEUE_ADD, Bundle(), "walk${++number}") ==
                    TextToSpeech.SUCCESS
                if (!said) { // the speech program was closed or updated
                    releaseFocus()
                    forget()
                }
            }
            done(said)
            next()
        }
    }

    fun status(language: String, done: (Status) -> Unit) = enqueue { next ->
        find(language) { status, _ ->
            done(status)
            next()
        }
    }

    private fun enqueue(task: (() -> Unit) -> Unit) {
        queue.addLast(task)
        if (!running) runNext()
    }

    private fun runNext() {
        val task = queue.removeFirstOrNull()
        running = task != null
        task?.invoke { main.post { runNext() } }
    }

    private fun forget() {
        found.values.distinct().forEach { it.shutdown() }
        found.clear()
    }

    private fun find(language: String, done: (Status, TextToSpeech?) -> Unit) {
        found[language]?.let { tts ->
            if (choose(tts, language) == "ok") return done(Status("ok", null), tts)
            forget()
        }
        // Without a name Android opens the main speech program.
        open(null) { first ->
            if (first == null) return@open done(Status("none", null), null)
            val names = first.engines.map { it.name }.filter { it != first.defaultEngine }
            search(language, first, first.defaultEngine, names, Status("none", null), done)
        }
    }

    private fun search(
        language: String, tts: TextToSpeech?, name: String?, others: List<String>,
        best: Status, done: (Status, TextToSpeech?) -> Unit
    ) {
        var result = best
        if (tts != null) {
            val state = choose(tts, language)
            Log.i("OpenWalk", "Voice $language in $name: $state")
            if (state == "ok") {
                found[language] = tts
                return done(Status("ok", name), tts)
            }
            tts.shutdown()
            if (state == "download" && best.state == "none") result = Status(state, name)
        }
        if (others.isEmpty()) return done(result, null)
        open(others.first()) {
            search(language, it, others.first(), others.drop(1), result, done)
        }
    }

    private fun open(name: String?, done: (TextToSpeech?) -> Unit) {
        var tts: TextToSpeech? = null
        var answered = false
        fun answer(success: Boolean) {
            if (answered) return
            answered = true
            if (success) prepare(tts!!) else tts?.shutdown()
            done(tts.takeIf { success })
        }
        tts = TextToSpeech(context, { status ->
            main.post { answer(status == TextToSpeech.SUCCESS) }
        }, name)
        // A broken program may never answer.
        main.postDelayed({ answer(false) }, 10_000)
    }

    private fun prepare(tts: TextToSpeech) {
        tts.setAudioAttributes(attributes)
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String?) {}
            override fun onDone(id: String?) = finished(id)
            @Deprecated("Required by the base class")
            override fun onError(id: String?) = finished(id)
            override fun onStop(id: String?, interrupted: Boolean) = finished(id)
        })
    }

    private fun finished(id: String?) {
        main.post { if (id == "walk$number") releaseFocus() }
    }

    private fun choose(tts: TextToSpeech, language: String): String = try {
        val locale = Locale.forLanguageTag(language)
        val known: List<SystemVoice> = tts.voices.orEmpty().filter {
            it.locale.isO3Language == locale.isO3Language
        }
        val offline = known.filter {
            !it.isNetworkConnectionRequired &&
                TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty()
        }
        val answer = tts.setLanguage(locale)
        when {
            offline.isNotEmpty() -> {
                if (tts.voice !in offline) tts.voice = offline.maxByOrNull { it.quality }
                "ok"
            }
            known.isNotEmpty() || answer == TextToSpeech.LANG_MISSING_DATA -> "download"
            // Some programs know the language but do not list their voices.
            answer >= TextToSpeech.LANG_AVAILABLE -> "ok"
            else -> "none"
        }
    } catch (e: Exception) {
        Log.w("OpenWalk", "Voice check", e)
        "none"
    }

    // Music becomes quieter while the app speaks.
    @Suppress("DEPRECATION")
    private fun takeFocus() {
        if (Build.VERSION.SDK_INT >= 26) {
            val request = focus ?: AudioFocusRequest
                .Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(attributes).build().also { focus = it }
            audio.requestAudioFocus(request)
        } else {
            audio.requestAudioFocus(null, AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
        }
    }

    @Suppress("DEPRECATION")
    private fun releaseFocus() {
        if (Build.VERSION.SDK_INT >= 26) focus?.let { audio.abandonAudioFocusRequest(it) }
        else audio.abandonAudioFocus(null)
    }
}
