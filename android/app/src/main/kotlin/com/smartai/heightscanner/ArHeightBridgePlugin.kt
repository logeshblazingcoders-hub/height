package com.smartai.heightscanner

import android.app.Activity
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.Image
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.view.Surface
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Frame
import com.google.ar.core.Plane
import com.google.ar.core.Pose
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.max
import kotlin.math.min

/**
 * Custom Flutter <-> Android Kotlin bridge for:
 * - ARCore capability detection (Tier 1A/1B/2/3)
 * - ARCore Session + Flutter SurfaceTexture rendering
 * - Floor plane height & Raw Depth distance estimation
 * - MediaPipe Pose + Segmentation Head-Top 3D height calculation
 */
class ArHeightBridgePlugin(
    private val activity: Activity,
    flutterEngine: FlutterEngine
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler, SensorEventListener, TextToSpeech.OnInitListener {

    private val methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "smart_ai_height/ar_control")
    private val eventChannel = EventChannel(flutterEngine.dartExecutor.binaryMessenger, "smart_ai_height/ar_stream")
    private val textureRegistry: TextureRegistry = flutterEngine.renderer
    private val mainHandler = Handler(Looper.getMainLooper())

    private var eventSink: EventChannel.EventSink? = null
    private var textureEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var glRenderer: GlCameraRenderer? = null
    private var arSession: Session? = null
    private var poseAnalyzer: PoseHeightAnalyzer? = null

    private val isRunning = AtomicBoolean(false)
    private var renderThread: Thread? = null

    private val sensorManager = activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var gravitySensor: Sensor? = sensorManager.getDefaultSensor(Sensor.TYPE_GRAVITY)
    @Volatile private var pitchDeg: Float = 0f
    @Volatile private var rollDeg: Float = 0f

    private var frameCounter = 0
    private var lastPoseResult: PoseAnalysisResult? = null
    private var lockedFloorY: Float? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    init {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
        tts = TextToSpeech(activity.applicationContext, this)
    }

    override fun onInit(status: Int) {
        if (status == TextToSpeech.SUCCESS) {
            tts?.language = Locale.US
            ttsReady = true
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkCapabilities" -> result.success(checkCapabilities())
            "startSession" -> {
                try {
                    val texId = startArSession()
                    result.success(mapOf("textureId" to texId, "modelAvailable" to (poseAnalyzer?.modelAvailable ?: false), "modelError" to poseAnalyzer?.initError))
                } catch (e: Exception) {
                    result.error("AR_START_FAILED", e.message, null)
                }
            }
            "stopSession" -> {
                stopArSession()
                result.success(true)
            }
            "resetFloor" -> {
                lockedFloorY = null
                result.success(true)
            }
            "speak" -> {
                val text = call.argument<String>("text")
                if (ttsReady && !text.isNullOrBlank()) {
                    tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "height_cue")
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun checkCapabilities(): Map<String, Any> {
        val availability = ArCoreApk.getInstance().checkAvailability(activity)
        val arSupported = availability.isSupported
        var rawDepthSupported = false
        var smoothDepthSupported = false

        if (arSupported) {
            try {
                val tempSession = Session(activity)
                rawDepthSupported = tempSession.isDepthModeSupported(Config.DepthMode.RAW_DEPTH_ONLY)
                smoothDepthSupported = tempSession.isDepthModeSupported(Config.DepthMode.AUTOMATIC)
                tempSession.close()
            } catch (_: Exception) {
            }
        }

        val tier = when {
            arSupported && rawDepthSupported -> "TIER_1_RAW_DEPTH"
            arSupported && smoothDepthSupported -> "TIER_1_SMOOTH_DEPTH"
            arSupported -> "TIER_2_PLANE_ONLY"
            else -> "TIER_3_NO_ARCORE"
        }

        return mapOf(
            "arSupported" to arSupported,
            "availability" to availability.name,
            "rawDepthSupported" to rawDepthSupported,
            "smoothDepthSupported" to smoothDepthSupported,
            "tier" to tier
        )
    }

    private fun startArSession(): Long {
        if (isRunning.get()) {
            return textureEntry?.id() ?: -1L
        }

        val session = Session(activity)
        val config = Config(session).apply {
            planeFindingMode = Config.PlaneFindingMode.HORIZONTAL
            updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE
            focusMode = Config.FocusMode.AUTO
            depthMode = when {
                session.isDepthModeSupported(Config.DepthMode.RAW_DEPTH_ONLY) -> Config.DepthMode.RAW_DEPTH_ONLY
                session.isDepthModeSupported(Config.DepthMode.AUTOMATIC) -> Config.DepthMode.AUTOMATIC
                else -> Config.DepthMode.DISABLED
            }
        }
        session.configure(config)
        session.setDisplayGeometry(Surface.ROTATION_0, 720, 1280)
        arSession = session

        poseAnalyzer = PoseHeightAnalyzer(activity)

        val entry = textureRegistry.createSurfaceTexture()
        textureEntry = entry
        val renderer = GlCameraRenderer(entry.surfaceTexture(), 720, 1280)
        glRenderer = renderer

        gravitySensor?.let {
            sensorManager.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME)
        }

        isRunning.set(true)
        renderThread = Thread {
            try {
                renderer.initGl()
                session.setCameraTextureName(renderer.oesTextureId)
                session.resume()

                val defaultQuad = floatArrayOf(0f, 1f, 1f, 1f, 0f, 0f, 1f, 0f)
                val transformedQuad = FloatArray(8)
                var texCoordsInitialized = false

                while (isRunning.get()) {
                    val frame = session.update()
                    if (!texCoordsInitialized || frame.hasDisplayGeometryChanged()) {
                        val inBuf = ByteBuffer.allocateDirect(defaultQuad.size * 4)
                            .order(ByteOrder.nativeOrder()).asFloatBuffer().apply { put(defaultQuad); position(0) }
                        val outBuf = ByteBuffer.allocateDirect(transformedQuad.size * 4)
                            .order(ByteOrder.nativeOrder()).asFloatBuffer()
                        frame.transformCoordinates2d(
                            com.google.ar.core.Coordinates2d.VIEW_NORMALIZED,
                            inBuf,
                            com.google.ar.core.Coordinates2d.TEXTURE_NORMALIZED,
                            outBuf
                        )
                        outBuf.get(transformedQuad)
                        renderer.updateTexCoords(transformedQuad)
                        texCoordsInitialized = true
                    }
                    renderer.drawFrame()

                    frameCounter++
                    processArFrame(session, frame, config.depthMode)
                }
            } catch (e: Exception) {
                emitError("ARLoop error: ${e.message}")
            } finally {
                try {
                    session.pause()
                    session.close()
                } catch (_: Exception) {
                }
                renderer.release()
            }
        }.apply { start() }

        return entry.id()
    }

    private fun processArFrame(session: Session, frame: Frame, depthMode: Config.DepthMode) {
        val camera = frame.camera
        val tracking = camera.trackingState == TrackingState.TRACKING

        // 1. Update floor plane (lowest horizontal upward-facing tracked plane)
        if (tracking) {
            var lowestY: Float? = null
            for (plane in session.getAllTrackables(Plane::class.java)) {
                if (plane.trackingState == TrackingState.TRACKING &&
                    plane.type == Plane.Type.HORIZONTAL_UPWARD_FACING &&
                    plane.subsumedBy == null
                ) {
                    val py = plane.centerPose.ty()
                    if (lowestY == null || py < lowestY) {
                        lowestY = py
                    }
                }
            }
            if (lowestY != null) {
                lockedFloorY = if (lockedFloorY == null) lowestY else (lockedFloorY!! * 0.8f + lowestY * 0.2f)
            }
        }

        val floorY = lockedFloorY
        val cameraHeightM = if (tracking && floorY != null) (camera.pose.ty() - floorY) else null

        // 2. Run MediaPipe Pose every 3rd frame to keep thermal/CPU usage low
        if (frameCounter % 3 == 0 && poseAnalyzer?.modelAvailable == true) {
            var camImage: Image? = null
            try {
                camImage = frame.acquireCameraImage()
                lastPoseResult = poseAnalyzer?.analyzeYuvImage(camImage, 90)
            } catch (_: Exception) {
            } finally {
                camImage?.close()
            }
        }

        val pose = lastPoseResult
        var personDistanceM: Float? = null
        var depthConfidence = 0f
        var measuredHeightCm: Float? = null

        if (tracking && pose != null && pose.personDetected) {
            // 3. Extract depth at torso ROI
            if (depthMode != Config.DepthMode.DISABLED) {
                val depthSample = sampleTorsoDepth(frame, pose, depthMode == Config.DepthMode.RAW_DEPTH_ONLY)
                if (depthSample != null) {
                    personDistanceM = depthSample.first
                    depthConfidence = depthSample.second
                }
            }

            // Fallback Tier 2 distance: ray-plane intersection from foot pixel onto floor plane
            if (personDistanceM == null && floorY != null) {
                personDistanceM = estimateDistanceFromFloorRay(frame, pose.footBottomX, pose.footBottomY, floorY)
                depthConfidence = if (personDistanceM != null) 0.55f else 0f
            }

            // 4. Compute 3D World-Space Height
            val dist = personDistanceM
            if (dist != null && dist in 1.0f..6.0f) {
                val intrinsics = camera.imageIntrinsics
                val dims = intrinsics.imageDimensions // [width, height] in sensor coords
                val fx = intrinsics.focalLength[0]
                val fy = intrinsics.focalLength[1]
                val cx = intrinsics.principalPoint[0]
                val cy = intrinsics.principalPoint[1]

                // Map normalized upright portrait (x,y) to sensor image coords (90 deg rotated)
                val headU = pose.headTopY * dims[0]
                val headV = (1f - pose.headTopX) * dims[1]
                val footU = pose.footBottomY * dims[0]
                val footV = (1f - pose.footBottomX) * dims[1]

                val headCam = floatArrayOf(
                    (headU - cx) * dist / fx,
                    -((headV - cy) * dist / fy),
                    -dist
                )
                val footCam = floatArrayOf(
                    (footU - cx) * dist / fx,
                    -((footV - cy) * dist / fy),
                    -dist
                )

                val headWorld = camera.pose.transformPoint(headCam)
                val footWorld = camera.pose.transformPoint(footCam)

                val baseFloorY = floorY ?: footWorld[1]
                val rawHeightM = headWorld[1] - baseFloorY
                if (rawHeightM in 0.5f..2.5f) {
                    measuredHeightCm = rawHeightM * 100f
                }
            }
        }

        // Emit telemetry every 2nd frame (~15 Hz)
        if (frameCounter % 2 == 0) {
            val payload = HashMap<String, Any?>()
            payload["tracking"] = tracking
            payload["floorLocked"] = (floorY != null)
            payload["cameraHeightM"] = cameraHeightM
            payload["personDistanceM"] = personDistanceM
            payload["depthConfidence"] = depthConfidence
            payload["pitchDeg"] = pitchDeg
            payload["rollDeg"] = rollDeg
            payload["heightCm"] = measuredHeightCm
            payload["personDetected"] = pose?.personDetected ?: false
            payload["fullBodyVisible"] = pose?.fullBodyVisible ?: false
            payload["postureValid"] = pose?.postureValid ?: false
            payload["headTopX"] = pose?.headTopX
            payload["headTopY"] = pose?.headTopY
            payload["footBottomX"] = pose?.footBottomX
            payload["footBottomY"] = pose?.footBottomY
            payload["avgVisibility"] = pose?.avgLandmarkVisibility ?: 0f
            payload["landmarks"] = pose?.landmarksFlat ?: emptyList<Float>()

            mainHandler.post {
                eventSink?.success(payload)
            }
        }
    }

    private fun sampleTorsoDepth(frame: Frame, pose: PoseAnalysisResult, isRaw: Boolean): Pair<Float, Float>? {
        var depthImg: Image? = null
        var confImg: Image? = null
        try {
            depthImg = if (isRaw) frame.acquireRawDepthImage16Bits() else frame.acquireDepthImage16Bits()
            if (isRaw) {
                confImg = frame.acquireRawDepthConfidenceImage()
            }
            val dW = depthImg.width
            val dH = depthImg.height
            val depthBuf = depthImg.planes[0].buffer.order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            val confBuf = confImg?.planes?.get(0)?.buffer

            // Map upright normalized torso box into landscape depth image coords
            val minU = max(0, ((pose.torsoMinY) * dW).toInt())
            val maxU = min(dW - 1, ((pose.torsoMaxY) * dW).toInt())
            val minV = max(0, ((1f - pose.torsoMaxX) * dH).toInt())
            val maxV = min(dH - 1, ((1f - pose.torsoMinX) * dH).toInt())

            val samples = ArrayList<Float>()
            var confSum = 0f
            val stepU = max(1, (maxU - minU) / 8)
            val stepV = max(1, (maxV - minV) / 8)

            var u = minU
            while (u <= maxU) {
                var v = minV
                while (v <= maxV) {
                    val idx = v * dW + u
                    val mm = depthBuf.get(idx).toInt() and 0xFFFF
                    val conf = if (confBuf != null) (confBuf.get(idx).toInt() and 0xFF) / 255f else 0.8f
                    if (mm in 500..6500 && conf >= 0.45f) {
                        samples.add(mm / 1000f)
                        confSum += conf
                    }
                    v += stepV
                }
                u += stepU
            }

            if (samples.size < 4) return null
            samples.sort()
            val median = samples[samples.size / 2]
            return Pair(median, confSum / samples.size)
        } catch (_: Exception) {
            return null
        } finally {
            depthImg?.close()
            confImg?.close()
        }
    }

    private fun estimateDistanceFromFloorRay(frame: Frame, normX: Float, normY: Float, floorY: Float): Float? {
        val camera = frame.camera
        val intrinsics = camera.imageIntrinsics
        val dims = intrinsics.imageDimensions
        val u = normY * dims[0]
        val v = (1f - normX) * dims[1]

        val rayDirCam = floatArrayOf(
            (u - intrinsics.principalPoint[0]) / intrinsics.focalLength[0],
            -((v - intrinsics.principalPoint[1]) / intrinsics.focalLength[1]),
            -1f
        )
        val rayDirWorld = camera.pose.rotateVector(rayDirCam)
        if (rayDirWorld[1] >= -0.05f) return null
        val t = (floorY - camera.pose.ty()) / rayDirWorld[1]
        return if (t in 1.0f..6.5f) t else null
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type == Sensor.TYPE_GRAVITY) {
            val gx = event.values[0]
            val gy = event.values[1]
            val gz = event.values[2]
            // Upright portrait: gy ~ +9.81; pitch = tilt forward/back, roll = tilt left/right
            pitchDeg = Math.toDegrees(atan2(gz.toDouble(), gy.toDouble())).toFloat()
            rollDeg = Math.toDegrees(atan2(gx.toDouble(), gy.toDouble())).toFloat()
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun emitError(msg: String) {
        mainHandler.post {
            eventSink?.error("AR_ERROR", msg, null)
        }
    }

    fun stopArSession() {
        isRunning.set(false)
        sensorManager.unregisterListener(this)
        try {
            renderThread?.join(1000)
        } catch (_: Exception) {
        }
        renderThread = null
        poseAnalyzer?.close()
        poseAnalyzer = null
        textureEntry?.release()
        textureEntry = null
        arSession = null
        glRenderer = null
        lockedFloorY = null
    }

    fun dispose() {
        stopArSession()
        tts?.stop()
        tts?.shutdown()
        tts = null
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
    }
}
