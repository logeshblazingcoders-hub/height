package com.smartai.heightscanner

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.YuvImage
import android.media.Image
import android.graphics.BitmapFactory
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.framework.image.ByteBufferExtractor
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarker
import java.io.ByteArrayOutputStream
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.max
import kotlin.math.min

data class PoseAnalysisResult(
    val personDetected: Boolean,
    val fullBodyVisible: Boolean,
    val postureValid: Boolean,
    val headTopX: Float,
    val headTopY: Float,
    val footBottomX: Float,
    val footBottomY: Float,
    val torsoCenterX: Float,
    val torsoCenterY: Float,
    val torsoMinX: Float,
    val torsoMaxX: Float,
    val torsoMinY: Float,
    val torsoMaxY: Float,
    val avgLandmarkVisibility: Float,
    val landmarksFlat: List<Float> // [x, y, visibility] * 33
)

/**
 * Runs MediaPipe PoseLandmarker with segmentation masks to extract
 * true head-top vertex, foot-bottom contact, and posture validity.
 */
class PoseHeightAnalyzer(context: Context) {
    private var poseLandmarker: PoseLandmarker? = null
    var modelAvailable: Boolean = false
        private set
    var initError: String? = null
        private set

    init {
        try {
            val baseOptions = BaseOptions.builder()
                .setModelAssetPath("pose_landmarker_full.task")
                .setDelegate(Delegate.GPU)
                .build()

            val options = PoseLandmarker.PoseLandmarkerOptions.builder()
                .setBaseOptions(baseOptions)
                .setRunningMode(RunningMode.IMAGE)
                .setNumPoses(1)
                .setMinPoseDetectionConfidence(0.6f)
                .setMinPosePresenceConfidence(0.6f)
                .setMinTrackingConfidence(0.6f)
                .setOutputSegmentationMasks(true)
                .build()

            poseLandmarker = PoseLandmarker.createFromOptions(context, options)
            modelAvailable = true
        } catch (e: Exception) {
            // Fallback to CPU delegate if GPU fails, or report missing model asset
            try {
                val baseOptions = BaseOptions.builder()
                    .setModelAssetPath("pose_landmarker_full.task")
                    .setDelegate(Delegate.CPU)
                    .build()
                val options = PoseLandmarker.PoseLandmarkerOptions.builder()
                    .setBaseOptions(baseOptions)
                    .setRunningMode(RunningMode.IMAGE)
                    .setNumPoses(1)
                    .setOutputSegmentationMasks(true)
                    .build()
                poseLandmarker = PoseLandmarker.createFromOptions(context, options)
                modelAvailable = true
            } catch (cpuEx: Exception) {
                modelAvailable = false
                initError = "MediaPipe init failed (ensure pose_landmarker_full.task is in assets): ${cpuEx.message}"
            }
        }
    }

    fun analyzeYuvImage(image: Image, rotationDegrees: Int): PoseAnalysisResult? {
        val landmarker = poseLandmarker ?: return null
        val bitmap = yuvToRotatedBitmap(image, rotationDegrees) ?: return null
        return try {
            val mpImage = BitmapImageBuilder(bitmap).build()
            val result = landmarker.detect(mpImage)
            if (result.landmarks().isEmpty()) {
                return PoseAnalysisResult(
                    personDetected = false,
                    fullBodyVisible = false,
                    postureValid = false,
                    headTopX = 0f, headTopY = 0f,
                    footBottomX = 0f, footBottomY = 0f,
                    torsoCenterX = 0.5f, torsoCenterY = 0.5f,
                    torsoMinX = 0f, torsoMaxX = 0f, torsoMinY = 0f, torsoMaxY = 0f,
                    avgLandmarkVisibility = 0f,
                    landmarksFlat = emptyList()
                )
            }

            val lm = result.landmarks()[0]
            val keyIndices = listOf(0, 2, 5, 7, 8, 11, 12, 23, 24, 25, 26, 27, 28, 29, 30)
            var visSum = 0f
            var allKeysVisible = true
            for (idx in keyIndices) {
                val vis = lm[idx].visibility().orElse(0f)
                visSum += vis
                if (vis < 0.55f) allKeysVisible = false
            }
            val avgVis = visSum / keyIndices.size

            val nose = lm[0]
            val leftEye = lm[2]
            val rightEye = lm[5]
            val leftEar = lm[7]
            val rightEar = lm[8]
            val leftShoulder = lm[11]
            val rightShoulder = lm[12]
            val leftHip = lm[23]
            val rightHip = lm[24]
            val leftKnee = lm[25]
            val rightKnee = lm[26]
            val leftAnkle = lm[27]
            val rightAnkle = lm[28]
            val leftHeel = lm[29]
            val rightHeel = lm[30]
            val leftFoot = lm[31]
            val rightFoot = lm[32]

            val eyeMidX = (leftEye.x() + rightEye.x()) * 0.5f
            val eyeMidY = (leftEye.y() + rightEye.y()) * 0.5f
            val earSpan = max(0.04f, abs(leftEar.x() - rightEar.x()))

            // Anthropometric fallback for crown vertex
            val eyeToNose = max(0.01f, abs(nose.y() - eyeMidY))
            var headTopY = max(0.0f, eyeMidY - 1.75f * eyeToNose)
            var headTopX = eyeMidX

            // Lowest foot landmark
            var footBottomY = maxOf(leftHeel.y(), rightHeel.y(), leftFoot.y(), rightFoot.y())
            val footBottomX = (leftAnkle.x() + rightAnkle.x()) * 0.5f

            // Refine headTopY and footBottomY using Segmentation Mask if available
            val masksOpt = result.segmentationMasks()
            if (masksOpt.isPresent && masksOpt.get().isNotEmpty()) {
                val segImage = masksOpt.get()[0]
                val segW = segImage.width
                val segH = segImage.height
                val floatBuf = ByteBufferExtractor.extract(segImage).asFloatBuffer()

                val minHeadCol = max(0, ((eyeMidX - earSpan * 1.4f) * segW).toInt())
                val maxHeadCol = min(segW - 1, ((eyeMidX + earSpan * 1.4f) * segW).toInt())
                val maxHeadRow = min(segH - 1, (eyeMidY * segH).toInt())
                val minSearchRow = max(0, ((eyeMidY - 4.5f * eyeToNose) * segH).toInt())

                var foundHeadRow = -1
                outerHead@ for (r in minSearchRow..maxHeadRow) {
                    var hitCount = 0
                    for (c in minHeadCol..maxHeadCol) {
                        val prob = floatBuf.get(r * segW + c)
                        if (prob > 0.55f) {
                            hitCount++
                            if (hitCount >= 3) {
                                foundHeadRow = r
                                break@outerHead
                            }
                        }
                    }
                }
                if (foundHeadRow >= 0) {
                    headTopY = foundHeadRow.toFloat() / segH.toFloat()
                }
            }

            val fullBody = allKeysVisible &&
                headTopY >= 0.03f &&
                footBottomY <= 0.97f &&
                (footBottomY - headTopY) >= 0.35f

            // Posture validation: knee angles & upright torso
            val leftKneeAngle = angleDeg(leftHip.x(), leftHip.y(), leftKnee.x(), leftKnee.y(), leftAnkle.x(), leftAnkle.y())
            val rightKneeAngle = angleDeg(rightHip.x(), rightHip.y(), rightKnee.x(), rightKnee.y(), rightAnkle.x(), rightAnkle.y())
            val shoulderMidX = (leftShoulder.x() + rightShoulder.x()) * 0.5f
            val hipMidX = (leftHip.x() + rightHip.x()) * 0.5f
            val torsoTilt = abs(shoulderMidX - hipMidX)
            val postureValid = leftKneeAngle >= 162f && rightKneeAngle >= 162f && torsoTilt <= 0.06f

            val torsoMinX = min(leftShoulder.x(), rightShoulder.x())
            val torsoMaxX = max(leftShoulder.x(), rightShoulder.x())
            val torsoMinY = min(leftShoulder.y(), rightShoulder.y())
            val torsoMaxY = max(leftHip.y(), rightHip.y())

            val flat = ArrayList<Float>(33 * 3)
            for (p in lm) {
                flat.add(p.x())
                flat.add(p.y())
                flat.add(p.visibility().orElse(0f))
            }

            PoseAnalysisResult(
                personDetected = true,
                fullBodyVisible = fullBody,
                postureValid = postureValid,
                headTopX = headTopX,
                headTopY = headTopY,
                footBottomX = footBottomX,
                footBottomY = footBottomY,
                torsoCenterX = (torsoMinX + torsoMaxX) * 0.5f,
                torsoCenterY = (torsoMinY + torsoMaxY) * 0.5f,
                torsoMinX = min(torsoMinX, torsoMaxX),
                torsoMaxX = max(torsoMinX, torsoMaxX),
                torsoMinY = min(torsoMinY, torsoMaxY),
                torsoMaxY = max(torsoMinY, torsoMaxY),
                avgLandmarkVisibility = avgVis,
                landmarksFlat = flat
            )
        } catch (_: Exception) {
            null
        } finally {
            bitmap.recycle()
        }
    }

    fun close() {
        poseLandmarker?.close()
        poseLandmarker = null
    }

    private fun angleDeg(ax: Float, ay: Float, bx: Float, by: Float, cx: Float, cy: Float): Float {
        val v1x = ax - bx
        val v1y = ay - by
        val v2x = cx - bx
        val v2y = cy - by
        val dot = v1x * v2x + v1y * v2y
        val cross = v1x * v2y - v1y * v2x
        return abs(Math.toDegrees(atan2(cross.toDouble(), dot.toDouble()))).toFloat()
    }

    private fun yuvToRotatedBitmap(image: Image, rotationDegrees: Int): Bitmap? {
        if (image.format != ImageFormat.YUV_420_888) return null
        val yBuffer = image.planes[0].buffer
        val uBuffer = image.planes[1].buffer
        val vBuffer = image.planes[2].buffer

        val ySize = yBuffer.remaining()
        val uSize = uBuffer.remaining()
        val vSize = vBuffer.remaining()
        val nv21 = ByteArray(ySize + uSize + vSize)

        yBuffer.get(nv21, 0, ySize)
        vBuffer.get(nv21, ySize, vSize)
        uBuffer.get(nv21, ySize + vSize, uSize)

        val yuvImage = YuvImage(nv21, ImageFormat.NV21, image.width, image.height, null)
        val out = ByteArrayOutputStream()
        yuvImage.compressToJpeg(Rect(0, 0, image.width, image.height), 85, out)
        val jpegBytes = out.toByteArray()
        val rawBitmap = BitmapFactory.decodeByteArray(jpegBytes, 0, jpegBytes.size) ?: return null

        if (rotationDegrees == 0) return rawBitmap
        val matrix = Matrix().apply { postRotate(rotationDegrees.toFloat()) }
        val rotated = Bitmap.createBitmap(rawBitmap, 0, 0, rawBitmap.width, rawBitmap.height, matrix, true)
        if (rotated != rawBitmap) rawBitmap.recycle()
        return rotated
    }
}
