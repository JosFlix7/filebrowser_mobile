package com.filebrowser_quantum_mobile

import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

// AudioServiceFragmentActivity extends FlutterFragmentActivity, which
// local_auth needs for the biometric prompt, and keeps the media session engine.
class MainActivity : AudioServiceFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        SpectrumBridge.register(flutterEngine)
    }
}
