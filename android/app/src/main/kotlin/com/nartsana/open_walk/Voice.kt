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
import java.util.Locale

/** Speaks with the voice of the phone, using only voices that work offline. */
class Voice(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private var engine: TextToSpeech? = null
    private var ready = false
    private val waiting = mutableListOf<(TextToSpeech?) -> Unit>()
    private var focus: AudioFocusRequest? = null
    private var number = 0

    /** Reports false if the phone has no voice for this language. */
    fun speak(text: String, language: String, done: (Boolean) -> Unit) = withEngine { tts ->
        if (tts == null || !choose(tts, language)) {
            done(false)
        } else {
            takeFocus()
            val result = tts.speak(text, TextToSpeech.QUEUE_ADD, Bundle(), "walk${++number}")
            done(result == TextToSpeech.SUCCESS)
        }
    }

    private fun withEngine(action: (TextToSpeech?) -> Unit) {
        if (ready) return action(engine)
        waiting += action
        if (engine != null) return
        engine = TextToSpeech(context) { status ->
            main.post {
                ready = status == TextToSpeech.SUCCESS
                val result = engine.takeIf { ready }
                if (ready) prepare(result!!) else engine = null
                waiting.toList().also { waiting.clear() }.forEach { it(result) }
            }
        }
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

    private fun choose(tts: TextToSpeech, language: String): Boolean {
        if (tts.setLanguage(Locale.forLanguageTag(language)) < TextToSpeech.LANG_AVAILABLE) return false
        val all: Set<SystemVoice> = try { tts.voices } catch (e: Exception) { null } ?: return true
        fun fits(v: SystemVoice?) = v != null && !v.isNetworkConnectionRequired &&
            TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in v.features.orEmpty() &&
            try { v.locale.isO3Language == Locale.forLanguageTag(language).isO3Language }
            catch (e: Exception) { false }
        if (all.isEmpty() || fits(tts.voice)) return true
        val offline = all.filter { fits(it) }.maxByOrNull { it.quality } ?: return false
        return tts.setVoice(offline) == TextToSpeech.SUCCESS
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
