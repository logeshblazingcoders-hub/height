package com.smartai.heightscanner

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var arBridge: ArHeightBridgePlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        arBridge = ArHeightBridgePlugin(this, flutterEngine)
    }

    override fun onDestroy() {
        arBridge?.dispose()
        arBridge = null
        super.onDestroy()
    }
}
