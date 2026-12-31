# Smart AI Height Scanner — Technical Implementation & Feasibility Plan (Flutter-First Architecture)

> **Document Status:** Planning & Feasibility Analysis Only (No code written, no dependencies installed, no builds executed)  
> **Primary Framework:** Flutter (Dart)  
> **Supporting Native Layer:** Android Kotlin (Platform Channels + Native ARCore / Depth / Sensor Bridge)  
> **Target Platform:** Android (API 24+ / Android 7.0+ minimum; API 26+ recommended)

---

## 0. Development Environment Inspection

Before planning implementation, the local workspace and toolchain were inspected:

- **Workspace Directory:** `d:\flutter\Smart-AI-Height-Scanner` — currently **empty** (no `pubspec.yaml`, `android/`, or `lib/` files exist).
- **Flutter SDK:** Not found in `PATH` or standard directories (`C:\flutter`, `C:\src\flutter`, `D:\flutter\flutter`).
- **Android SDK / Studio:** `ANDROID_HOME` and `ANDROID_SDK_ROOT` are unset; `adb` and Android Studio were not found in default paths.
- **Java / JDK:** `java` was not found in `PATH`.

**Prerequisite Before Phase 1:** Install Flutter SDK (3.24+ / 3.27+ stable), Android Studio with Android SDK (API 34/35), JDK 17, and configure `ANDROID_HOME` and `flutter doctor`.

---

## 1. Executive Summary & Realistic Accuracy Expectations

**Smart AI Height Scanner** aims to measure human standing height offline using an Android smartphone's live camera, on-device AI body landmark/segmentation detection, and ARCore depth/plane tracking—built with **Flutter (Dart)** as the primary application framework.

### Realistic Achievable Accuracy
We explicitly **do not** claim 100% or guaranteed $\le 1\text{ cm}$ accuracy across all conditions. Based on smartphone ARCore Depth API physics, pose landmark jitter, and cranial vertex estimation:

| Device Tier | Technology Used | Realistic MAE (Ideal Conditions) | Typical Error Range | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **Tier 1A** | ARCore + Hardware ToF / LiDAR Depth + Segmentation | **1.0 – 2.0 cm** | $\pm 1.0\text{ to }2.5\text{ cm}$ | Closest to the 1 cm ambitious target. |
| **Tier 1B** | ARCore + Software Depth-from-Motion + Segmentation | **1.5 – 3.0 cm** | $\pm 1.5\text{ to }4.0\text{ cm}$ | Requires slight camera parallax motion to build depth map. |
| **Tier 2** | ARCore Plane Detection (No Depth API) + Pinhole Geometry | **2.5 – 4.5 cm** | $\pm 2.5\text{ to }6.0\text{ cm}$ | Relies on floor plane + camera intrinsics + vertical assumption. |
| **Tier 3** | No ARCore (Camera + IMU + Optional Reference Object) | **Unreliable without reference** | $> 5\text{ cm}$ (uncalibrated) | Must block uncalibrated claims or require a physical reference (e.g., A4/credit card). |

**Why 1.0 cm is ambitious:** At a $3.0\text{ m}$ distance on a 1080p vertical sensor ($\sim 1920\text{ px}$ covering $\sim 2.4\text{ m}$ vertically), $1\text{ pixel} \approx 1.25\text{ mm}$, but AI pose/segmentation jitter at the hair/crown and foot-floor boundary is typically $\pm 5\text{–}12\text{ px}$ ($\pm 0.6\text{–}1.5\text{ cm}$), compounded by ARCore depth/plane noise ($\pm 0.5\text{–}2.0\%$). Multi-frame averaging and outlier rejection are mandatory to approach $\sim 1\text{–}2\text{ cm}$.

---

## 2. Project Architecture (Flutter-First)

Flutter owns **100% of the UI, navigation, state management, local database, business logic, and mathematical aggregation**, while a **custom native Android Kotlin plugin** (`smart_height_ar_bridge`) handles low-level ARCore, Depth API, `Camera2` intrinsics, and high-frequency IMU/pose coordination that no existing `pub.dev` plugin exposes cleanly.

### High-Level Architecture Diagram

```text
+-------------------------------------------------------------------------+
|                        FLUTTER (DART) LAYER                             |
|                                                                         |
|  +-----------------------+    +--------------------------------------+  |
|  | Presentation (UI/UX)  |    | Domain & Math Engine (Dart Isolates) |  |
|  | - 9 App Screens       |    | - Positioning Guidance State Machine |  |
|  | - Red/Green HUD       |<-->| - Multi-Frame Sliding Window         |  |
|  | - AR/Pose Overlay     |    | - MAD/IQR Outlier Rejection          |  |
|  +-----------------------+    | - Confidence Scorer (0-100%)         |  |
|             ^                 +--------------------------------------+  |
|             |                                    ^                      |
|             v                                    |                      |
|  +-----------------------+    +------------------+-------------------+  |
|  | State (Riverpod)      |    | Data Layer (Drift / SQLite)          |  |
|  | - ScannerController   |    | - MeasurementHistoryTable            |  |
|  | - CalibrationSettings |    | - DeviceCapabilityCache              |  |
|  +-----------------------+    +--------------------------------------+  |
+-------------+------------------------------------+----------------------+
              | MethodChannel + EventChannel       | Texture / AndroidView
              v                                    v
+-------------------------------------------------------------------------+
|                   NATIVE ANDROID (KOTLIN) SUPPORT LAYER                 |
|                                                                         |
|  +----------------------------------+  +-----------------------------+  |
|  | ARCore + Depth Engine (Kotlin)   |  | AI Pose + Segmentation      |  |
|  | - ArCoreApk.checkAvailability()  |  | - MediaPipe PoseLandmarker  |  |
|  | - Session (Depth / RawDepth)     |  |   (33 landmarks + seg mask) |  |
|  | - Floor Plane Detection (Anchor) |  |   OR ML Kit Pose + Seg      |  |
|  | - Camera Intrinsics (fx, fy, cx) |  | - GPU/NNAPI Delegate        |  |
|  +----------------------------------+  +-----------------------------+  |
|  +-------------------------------------------------------------------+  |
|  | Sensor Fusion (SensorManager: TYPE_ROTATION_VECTOR, TYPE_GRAVITY) |  |
|  +-------------------------------------------------------------------+  |
+-------------------------------------------------------------------------+
```

### Responsibility Split: Flutter vs. Native Android Kotlin

| Capability | Implemented In | Justification |
| :--- | :--- | :--- |
| All 9 UI Screens, Themes, Settings, History UI | **Flutter (Dart)** | Mandatory Flutter-first requirement; 60/120 fps declarative UI. |
| Red/Green Positioning HUD & Audio/Haptic Feedback | **Flutter (Dart)** | Smooth animated overlays driven by state stream. |
| Multi-frame averaging, outlier rejection, confidence score | **Flutter (Dart Isolate)** | Pure math; keeps UI thread completely unblocked. |
| Local Measurement History & Preferences | **Flutter (`drift` + `sqlite3`)** | Offline-first relational storage in Dart. |
| ARCore Session, Floor Plane, `acquireRawDepthImage16Bits()` | **Native Android (Kotlin)** | No `pub.dev` plugin exposes ARCore Raw Depth API or camera intrinsics. |
| Camera Preview Rendering in AR Mode | **Native Kotlin -> Flutter `Texture` / `PlatformView`** | ARCore owns the `Camera2` session exclusively; sharing frames via a Flutter `Texture` (SurfaceTexture) avoids double-camera conflicts. |
| AI Pose + Segmentation Inference | **Native Kotlin (MediaPipe Tasks) OR Flutter (`google_mlkit_pose_detection`)** | Running MediaPipe `PoseLandmarker` natively on the same ARCore `Image` (`frame.acquireCameraImage()`) avoids copying YUV frames across platform channels at 30 fps. |
| Pitch/Roll Gravity Vector | **Native Kotlin (`SensorManager`) or `sensors_plus`** | Native `TYPE_ROTATION_VECTOR` / `TYPE_GRAVITY` synchronized with ARCore frame timestamps is more accurate. |

> **Critical Architectural Insight:** On Android, **ARCore takes exclusive ownership of the camera hardware** during an AR session. Therefore, you **cannot** run Flutter's `camera` plugin simultaneously with ARCore. In Tier 1 & Tier 2 (ARCore modes), native Kotlin acquires the camera via ARCore, renders to a Flutter `Texture` (via `TextureRegistry.SurfaceTextureEntry`), and runs MediaPipe on `frame.acquireCameraImage()`. Flutter's `camera` plugin is used only for Tier 3 (non-ARCore fallback).

---

## 3. Recommended Technology Stack & Package Evaluation

| Component | Recommended Package / Library | License | Maintenance & Android Support | Role |
| :--- | :--- | :--- | :--- | :--- |
| **UI Framework** | Flutter (Dart 3.5+) | BSD-3-Clause | Google-backed, active | Primary app framework |
| **State Management** | `flutter_riverpod` | MIT | Actively maintained | Reactive scanner & settings state |
| **Navigation** | `go_router` | BSD-3-Clause | Official Flutter team | Declarative routing for 9 screens |
| **Local Database** | `drift` + `sqlite3_flutter_libs` | MIT / Apache-2.0 | Actively maintained, type-safe | Offline measurement history |
| **AI Body Detection (Option A - Recommended)** | Native `com.google.mediapipe:tasks-vision` (Kotlin) bridged to Flutter | Apache-2.0 | Official Google MediaPipe Tasks | 33 landmarks + **segmentation mask** + GPU delegate on ARCore frames |
| **AI Body Detection (Option B - Fallback)** | `google_mlkit_pose_detection` (pub.dev) | Google APIs ToS (Free) | Actively maintained (`^0.16.x`) | Good for Tier 3 (`camera` plugin), but lacks unified ARCore frame sharing |
| **AR & Depth** | Custom Kotlin plugin wrapping `com.google.ar:core` | Apache-2.0 | Official Google ARCore SDK | Floor plane, Raw Depth API, camera pose & intrinsics |
| **Image Processing** | `opencv_dart` (or native C++/Kotlin OpenCV) | Apache-2.0 | Active (`v2.x` Native Assets) | Contour/edge refinement on head-top ROI & perspective math |
| **Sensors** | Native `SensorManager` + `sensors_plus` | BSD-3-Clause | Flutter Community Plus | Pitch/roll/tilt & motion stability |
| **Permissions** | `permission_handler` | MIT | Actively maintained | Camera & storage/export permissions |

### Why NOT `ar_flutter_plugin` / `arcore_flutter_plus`?
1. Existing `pub.dev` AR plugins wrap legacy Sceneform/ARCore object placement APIs and **do not expose `Config.DepthMode.RAW_DEPTH_ONLY`**, `frame.acquireRawDepthImage16Bits()`, `acquireRawDepthConfidenceImage()`, or `CameraIntrinsics`.
2. Many community forks have inconsistent maintenance with newer Android Gradle Plugin (AGP 8+) and Flutter 3.24+ embedding.
3. A focused ~400–600 line custom Kotlin plugin (`MethodChannel` + `EventChannel` + `Texture`) is cleaner, faster, and gives full control over ARCore lifecycle and memory disposal.

---

## 4. Complete Application Workflow

1. **Launch & Capability Check:**
   - App starts on **Splash Screen**, initializes Drift DB, and queries native Kotlin `checkDeviceCapabilities()`.
   - Device is classified into **Tier 1A** (ARCore + HW Depth), **Tier 1B** (ARCore + Depth-from-Motion), **Tier 2** (ARCore Plane only), or **Tier 3** (No ARCore).
2. **Home Screen:**
   - Displays current device tier badge, quick start for **Live Height Measurement**, recent measurements, and **Device Compatibility** details.
3. **Live Height Scanner Initialization:**
   - Requests Camera permission.
   - Opens ARCore session (Tier 1/2) or CameraX/Flutter `camera` (Tier 3).
   - **Step 3a — Floor Calibration:** Prompts user to point camera slightly downward at the floor and perform a gentle 1–2 second micro-sweep so ARCore detects the horizontal `Plane` ($Y_{\text{floor}}$) and initializes Depth-from-Motion parallax.
4. **Real-Time Positioning Guidance Loop (30 fps):**
   - Native layer streams `{pitch, roll, cameraHeightAboveFloor, personDistance, landmarks, headTopY, footBottomY, postureFlags}` to Flutter at ~15–30 Hz.
   - Flutter evaluates the **Positioning State Machine** and renders dynamic **RED / GREEN** guidance banners + visual alignment silhouette.
5. **Auto-Capture & Multi-Frame Scanning:**
   - Once all conditions stay **GREEN** continuously for $0.8\text{ s}$ (configurable), scanning begins automatically (or on shutter tap).
   - Captures **15–20 valid frames** over $\sim 1.5\text{–}2.5\text{ s}$ while checking motion stability.
6. **Calculation & Confidence Scoring (Dart Isolate):**
   - Rejects frames with low landmark visibility, high depth noise, or motion spikes.
   - Applies MAD/IQR outlier filtering and computes weighted mean height + confidence score ($0\text{–}100\%$).
   - If confidence $< 75\%$ (configurable threshold), rejects result and prompts **"Low Confidence — Please Rescan"** with the specific reason (e.g., *"Move slightly to refresh depth"* or *"Keep feet visible"*).
7. **Result & History:**
   - Displays height in **cm** (e.g., `174.3 cm`) and **ft / in** (e.g., `5' 8.6"`), confidence badge, and option to save to local Drift SQLite history.

---

## 5. Camera Positioning Correction Algorithm

Phone IMU sensors (accelerometer/gyroscope) **cannot** measure absolute physical height above the floor—they only measure orientation (pitch, roll) and relative acceleration.

### How Each Metric Is Actually Measured
1. **Camera Tilt (Pitch & Roll):**
   - Derived from Android `TYPE_ROTATION_VECTOR` / `TYPE_GRAVITY` fused with ARCore `frame.camera.pose.rotationQuaternion`.
   - Target: Vertical portrait orientation with pitch within $\pm 3.0^\circ$ of vertical ($90^\circ$ to floor) and roll within $\pm 2.5^\circ$ of level.
2. **Camera Height Above Floor ($H_{\text{cam}}$):**
   - Computed from ARCore's detected horizontal floor plane:
     $$H_{\text{cam}} = Y_{\text{camera\_pose}} - Y_{\text{floor\_plane}}$$
   - Target: Configurable, default $1.00\text{ m}$ (acceptable band: $0.85\text{ m} \le H_{\text{cam}} \le 1.15\text{ m}$).
3. **Camera-to-Person Distance ($D_{\text{person}}$):**
   - **Tier 1:** Median of valid ARCore Raw Depth pixels inside the torso bounding box (shoulders to hips, where depth is largest and cleanest).
   - **Tier 2:** Ray-plane intersection of the person's ankle/foot midpoint onto the ARCore floor plane.
   - Target: Configurable, default $3.00\text{ m}$ (acceptable band: $2.50\text{ m} \le D_{\text{person}} \le 3.50\text{ m}$).
4. **Full Body Framing & Posture:**
   - Head-top pixel $y_{\text{top}} \ge 0.05 \times H_{\text{img}}$ (5% top margin) and foot-bottom pixel $y_{\text{bottom}} \le 0.95 \times H_{\text{img}}$ (5% bottom margin).
   - All key landmarks (nose, shoulders, hips, knees, ankles) have visibility confidence $> 0.70$.

### Dynamic Red/Green Guidance Priority & Hysteresis
To prevent flickering between states, apply **hysteresis** (e.g., $\pm 0.05\text{ m}$ / $\pm 0.5^\circ$ deadband) and evaluate in strict priority order:

| Priority | Condition Check | Display State |
| :---: | :--- | :--- |
| 1 | Floor plane not yet tracked (Tier 1/2) | **RED – Point Slowly at Floor to Calibrate** |
| 2 | No person detected or $< 50\%$ landmarks visible | **RED – Stand in Front of Camera** |
| 3 | Head margin $< 5\%$ or Feet margin $< 5\%$ or ankles missing | **RED – Adjust Framing (Show Full Body)** |
| 4 | $|\text{Pitch}| > 3.0^\circ$ or $|\text{Roll}| > 2.5^\circ$ | **RED – Straighten Camera** |
| 5 | $H_{\text{cam}} < 0.85\text{ m}$ | **RED – Raise Camera** |
| 6 | $H_{\text{cam}} > 1.15\text{ m}$ | **RED – Lower Camera** |
| 7 | $D_{\text{person}} < 2.50\text{ m}$ | **RED – Move Back** |
| 8 | $D_{\text{person}} > 3.50\text{ m}$ | **RED – Move Closer** |
| 9 | Posture check failed (slouching / knees bent) | **AMBER/RED – Stand Straight & Face Camera** |
| 10 | All conditions satisfied | **GREEN – Perfect Position** |

---

## 6. AI Human Body Detection Approach

### Recommended Model: MediaPipe `PoseLandmarker` (Full / Heavy) with Segmentation Mask
- **Why MediaPipe `PoseLandmarker` over basic ML Kit Pose?**
  - Both output **33 3D landmarks** (nose, eyes, ears, shoulders, elbows, wrists, hips, knees, ankles, heels, foot indices).
  - Crucially, **neither model has a "top of head / cranial vertex" landmark**—the highest landmark is the eye/nose region! Using the nose (`0`) directly underestimates height by **10–14 cm**.
  - MediaPipe `PoseLandmarker` supports `outputSegmentationMasks = true`, providing a per-pixel human silhouette mask on-device.

### Solving Head-Top Vertex & Foot-Floor Contact
1. **Primary Head-Top Method (Segmentation Mask):**
   - Crop a vertical search region above the eye midpoint `(landmark[2], landmark[5])` and within horizontal ear bounds.
   - Scan rows top-down where segmentation confidence $> 0.55$ (refined via OpenCV morphological closing to remove single-pixel noise). The topmost row $y_{\text{head\_top}}$ is the true visual crown/hairline.
2. **Fallback / Sanity Check (Anthropometric Ratio):**
   - Compute $d_{\text{eye\_nose}} = |y_{\text{nose}} - y_{\text{eye\_mid}}|$ and $d_{\text{ear\_width}}$.
   - Expected crown offset above eye line is $\approx 1.7 \times d_{\text{eye\_nose}}$ (clamped against segmentation output to prevent hat/ponytail spikes).
3. **Foot / Floor Contact:**
   - Use the lower of `left_heel (29)`, `right_heel (30)`, `left_foot_index (31)`, `right_foot_index (32)` cross-checked with the lowest row of the segmentation mask.
4. **Posture Validation:**
   - **Knee Straightness:** Angle $(\text{hip}, \text{knee}, \text{ankle}) \ge 168^\circ$ on both legs.
   - **Torso Uprightness:** Horizontal offset between shoulder midpoint and hip midpoint $< 5\%$ of torso length.
   - **Facing Camera:** Left/right shoulder $Z$-difference and hip $Z$-difference within threshold (person not standing sideways).

---

## 7. ARCore Depth Measurement Approach

### Depth Modes & APIs
- **Primary:** `Config.DepthMode.RAW_DEPTH_ONLY` using `frame.acquireRawDepthImage16Bits()` + `frame.acquireRawDepthConfidenceImage()`.
  - *Why Raw Depth?* Smooth Depth interpolates across edges (blending the head into the background wall at 3 m, which corrupts head-top depth). Raw Depth preserves sharp geometric edges and gives per-pixel confidence ($0\text{–}255$).
- **Fallback:** `Config.DepthMode.AUTOMATIC` if Raw Depth is unsupported or sparse.

### Handling ARCore Depth-from-Motion Limitations
- On phones **without** a hardware Time-of-Flight (ToF) sensor, ARCore uses **Depth-from-Motion** (monocular parallax).
- **Important Technical Catch:** If the user puts the phone on a **completely static tripod**, Depth-from-Motion produces stale or empty depth maps!
- **Solution:**
  1. During Floor Calibration, guide the user to make a gentle $10\text{–}15\text{ cm}$ lateral/arc movement before holding steady.
  2. Anchor the detected **floor plane** and **person's torso depth** in ARCore World Space (`Anchor`), so even if Raw Depth momentarily thins out while holding still, the 3D floor-to-camera geometry remains locked.

---

## 8. Height Calculation Methodology

We combine **3D Pinhole Projection**, **ARCore World-Space Gravity Alignment**, and **Multi-Frame Statistical Filtering**.

### Step-by-Step Math (Single Frame)
1. **Obtain Camera Intrinsics** from `frame.camera.imageIntrinsics` (or `Camera2` `LENS_INTRINSIC_CALIBRATION`): focal lengths $(f_x, f_y)$ and principal point $(c_x, c_y)$ in pixels.
2. **Determine Subject Depth $Z_p$:**
   - Sample valid Raw Depth pixels (confidence $\ge 128$) inside the torso polygon (shoulders to hips).
   - Take the **median** depth $Z_{\text{torso}}$ (robust against background bleed).
   - Cross-check against ARCore floor-plane ray intersection at the foot pixel $(u_{\text{foot}}, v_{\text{foot}})$.
3. **Unproject Head-Top and Foot-Bottom to 3D Camera Space:**
   For pixel $(u, v)$ at depth $Z$:
   $$X_{\text{cam}} = \frac{(u - c_x) \cdot Z}{f_x}, \quad Y_{\text{cam}} = \frac{(v - c_y) \cdot Z}{f_y}, \quad Z_{\text{cam}} = Z$$
   *(Note: Account for camera pitch $\theta$ relative to gravity so $Y$ is projected onto the true vertical gravity vector rather than the tilted sensor plane!)*
4. **Gravity-Aligned Vertical Height (Preferred ARCore Method):**
   - Transform $\mathbf{P}_{\text{head\_cam}}$ and $\mathbf{P}_{\text{foot\_cam}}$ into ARCore **World Space** using `frame.camera.pose` (which is gravity-aligned by ARCore VIO):
     $$\mathbf{P}_{\text{world}} = \mathbf{T}_{\text{cam}\to\text{world}} \cdot \mathbf{P}_{\text{cam}}$$
   - Compute height directly against the tracked floor plane $Y_{\text{floor}}$:
     $$H_{\text{raw}} = Y_{\text{head\_world}} - \min\left(Y_{\text{foot\_world}}, Y_{\text{floor}}\right)$$
   - This automatically corrects perspective foreshortening and small camera pitch/roll errors!

### Multi-Frame Aggregation & Confidence Scoring
- Collect $N = 20$ frames over $\sim 2\text{ s}$.
- **Outlier Rejection:** Compute median $M$ and Median Absolute Deviation ($\text{MAD}$). Discard any frame where $|H_i - M| > 2.0 \times \text{MAD}$.
- **Confidence Score ($0\text{–}100\%$):** Weighted composite of:
  - Depth confidence & valid pixel ratio in torso/head ($35\%$)
  - Pose landmark visibility & posture score ($25\%$)
  - Inter-frame height variance / stability ($\sigma_H < 0.8\text{ cm}$) ($25\%$)
  - ARCore `TrackingState == TRACKING` & floor plane stability ($15\%$)
- **Gate:** If `confidence < 75%` or remaining valid frames $< 10$, **do not display a height**; prompt for rescan.
- **Display:** Output both `cm` (1 decimal place, e.g. `175.2 cm`) and `ft / in` (e.g. `5' 9.0"`).

---

## 9. Device Compatibility Strategy

The app must **never** silently output low-quality guesses as accurate measurements.

| Tier | Detection Criteria | Measurement Engine | UI Disclosure |
| :--- | :--- | :--- | :--- |
| **Tier 1 (Recommended)** | `ArCoreApk` supported + `session.isDepthModeSupported(RAW_DEPTH_ONLY or AUTOMATIC)` | Full ARCore Floor Plane + Raw Depth + MediaPipe Pose/Seg | Badge: **"High Precision (AR + Depth)"** |
| **Tier 2 (Limited)** | `ArCoreApk` supported, Depth API **not** supported | ARCore Floor Plane + Pinhole Ray Projection + MediaPipe | Badge: **"Standard Precision (AR Plane Only — No Depth)"** |
| **Tier 3 (Unsupported)** | Device does not support ARCore | Camera + IMU + **Mandatory Physical Reference Object** (or block live measurement) | Warning screen on **Device Compatibility**; blocks uncalibrated scans |

---

## 10. Offline Processing & Licensing Architecture

- **100% Offline:** All models (`pose_landmarker_full.task` ~9 MB), OpenCV native libraries, ARCore processing, and Drift SQLite database run locally on-device. No internet, user accounts, or cloud endpoints are required.
- **Commercial Licensing Audit:**
  - **Flutter, Dart, Riverpod, GoRouter, Drift:** BSD-3-Clause / MIT (Commercial-friendly).
  - **Google ARCore SDK (`com.google.ar:core`):** Apache-2.0 (Free, commercial-friendly; note that Google Play Services for AR is installed/updated via Play Store on user devices).
  - **MediaPipe Tasks (`tasks-vision`) & Models:** Apache-2.0 (Free, commercial-friendly, fully offline).
  - **OpenCV (`opencv_dart`):** Apache-2.0 (Free, commercial-friendly).
  - **Google ML Kit (if used as fallback):** Free for commercial use under Google APIs ToS, on-device, but prohibits reverse-engineering models.

---

## 11. UI/UX Screen Structure (Flutter)

All 9 screens are implemented in Flutter using Material 3, dark/light support, and high-contrast outdoor-readable HUD elements:

1. **Splash Screen:** Brand logo, offline initialization, native capability check.
2. **Home Screen:** Prominent "Start Live Height Scan" CTA, device tier status pill, last measurement card, quick navigation.
3. **Live Height Scanner:** Full-screen camera/AR texture feed, dynamic top Red/Green guidance banner, vertical body-alignment silhouette guide, live telemetry chips (Distance, Tilt, Height), shutter/auto-scan progress ring.
4. **Camera Positioning Guide:** Interactive visual tutorial showing ideal setup ($1\text{ m}$ height, $3\text{ m}$ distance, level phone, barefoot, flat floor).
5. **Scanning & Detection Screen (Overlay/State):** Real-time 33-point skeleton + subtle segmentation outline, progress bar for 20-frame capture, stability indicator.
6. **Height Measurement Result:** Large `cm` and `ft/in` readout, Confidence Score gauge, Posture/Depth quality breakdown, "Save to History" & "Rescan" buttons.
7. **Measurement History:** Searchable/filterable local Drift SQLite list, profile tags (optional local names), trend chart, CSV/JSON local export.
8. **Device Compatibility Information:** Hardware report (ARCore status, Depth API support, ToF sensor presence, Camera intrinsics availability, Tier classification).
9. **Settings:** Configurable target distance ($2.0\text{–}4.0\text{ m}$), target camera height ($0.8\text{–}1.3\text{ m}$), angle tolerances, default units (`cm` / `ft-in`), voice/haptic guidance toggle, confidence threshold.

---

## 12. Accuracy Validation Methodology

Before release, validate against a **certified wall-mounted stadiometer** (resolution $0.1\text{ cm}$):

### Test Matrix
- **Devices:** At least 4–5 Android devices spanning Tier 1A (ToF), Tier 1B (Depth-from-Motion flagship & mid-range), and Tier 2 (ARCore without Depth).
- **Subjects:** $\ge 15$ individuals spanning heights $120\text{ cm}$ to $195\text{ cm}$, varied hair styles and clothing.
- **Conditions:**
  - *Lighting:* Bright indoor, dim indoor ($\sim 50\text{ lux}$), outdoor shade.
  - *Floors:* Matte tile, hardwood, patterned carpet, plain concrete.
  - *Distances & Camera Heights:* $2.5\text{ m}, 3.0\text{ m}, 3.5\text{ m}$ and $0.85\text{ m}, 1.0\text{ m}, 1.15\text{ m}$.
  - *Postures:* Straight barefoot (control) vs. slouched, knees bent, shoes/hat (to verify rejection).

### Target Validation Report Metrics
- **Mean Absolute Error (MAE):** $\frac{1}{n}\sum |H_{\text{app}} - H_{\text{true}}|$
- **Maximum Observed Error:** $\max |H_{\text{app}} - H_{\text{true}}|$
- **95% Limits of Agreement (Bland-Altman):** $\text{Bias} \pm 1.96 \times \text{SD}$
- **Failure / Rejection Rate:** % of scans correctly flagged as low-confidence under bad conditions.

---

## 13. Potential Technical Limitations & Unresolved Challenges

1. **Hair Volume, Hats, & Loose Clothing:** Segmentation masks include voluminous hair or hats as part of the head silhouette, adding $1\text{–}4\text{ cm}$. *Mitigation:* Warn user to tie hair flat / remove hats; cross-check against facial landmarks.
2. **Featureless / Reflective Floors:** Plain white tiles or glossy floors cause ARCore plane detection to fail or drift. *Mitigation:* Detect poor feature points and prompt user to place a textured mat/object nearby or move slightly.
3. **Static Tripod vs. Depth-from-Motion:** Without a ToF sensor, a completely stationary phone cannot generate new parallax depth. *Mitigation:* Require a brief 1-second micro-sweep before locking measurement.
4. **Thermal Throttling & Frame Drops:** Running ARCore + Raw Depth + MediaPipe Pose at 30 fps is CPU/GPU intensive. *Mitigation:* Run MediaPipe inference at 10–15 fps (every 2nd/3rd ARCore frame) on GPU delegate while keeping camera preview at 30 fps.
5. **Flutter Platform Channel Overhead:** Never send raw RGBA/YUV images over `MethodChannel` to Dart. Keep ARCore + MediaPipe + OpenCV ROI cropping in native Kotlin/C++ and send only lightweight JSON/Float64 landmark & depth summaries to Flutter.

---

## 14. Development Phases & Estimated Effort

| Phase | Scope | Estimated Effort |
| :--- | :--- | :---: |
| **Phase 0: Environment & Scaffolding** | Install Flutter/Android SDK, create project, configure Gradle/NDK, Riverpod, Drift | **1 week** |
| **Phase 1: Native ARCore + Texture Bridge** | Custom Kotlin plugin: ARCore session, Flutter `Texture`, floor plane, Raw Depth, intrinsics | **2 – 3 weeks** |
| **Phase 2: AI Pose & Head-Top Pipeline** | Integrate MediaPipe `PoseLandmarker` + segmentation mask + OpenCV ROI crown refinement | **2 weeks** |
| **Phase 3: Positioning Guidance & Math Engine** | Dart Isolates for Red/Green state machine, 3D world projection, MAD filtering, confidence | **2 weeks** |
| **Phase 4: Flutter UI/UX (9 Screens)** | Build all 9 screens, live HUD overlays, Drift history, settings, device tier UI | **2 – 3 weeks** |
| **Phase 5: Stadiometer Validation & Tuning** | Multi-device field testing, MAE/Bland-Altman analysis, threshold calibration | **2 weeks** |
| **Total Estimated Effort** | **End-to-End MVP to Validated Release** | **~11 – 13 weeks** |

---

## 15. Free vs. Paid Components

| Item | Cost | Notes |
| :--- | :--- | :--- |
| Flutter SDK, Dart, Riverpod, Drift, GoRouter | **$0 (Free / Open Source)** | BSD / MIT |
| Google ARCore SDK & Depth API | **$0 (Free)** | Apache-2.0 |
| MediaPipe Tasks (`PoseLandmarker`) & OpenCV | **$0 (Free)** | Apache-2.0 |
| Backend / Cloud AI / Subscriptions | **$0 (None)** | 100% offline on-device |
| **Google Play Console Registration** | **$25 USD (One-time)** | Unavoidable for Play Store publishing |
| **Physical Validation Equipment** | **~$30–$100 USD** | Reliable stadiometer/tape + test devices (if not already owned) |

---

## 16. Risks & Alternative Approaches

- **Risk 1: ARCore Depth unavailable on target budget devices.**
  - *Alternative:* Use **Tier 2** (ARCore Floor Plane + Pinhole Projection) or offer an optional **Physical Reference Mode** (person holds/stands next to a standard A4 sheet or credit card, using OpenCV `solvePnP` for scale).
- **Risk 2: MediaPipe + ARCore memory pressure on 4 GB RAM devices.**
  - *Alternative:* Use `pose_landmarker_lite.task` on low-RAM devices and downsample AI input resolution to `256x256` / `480x640` while keeping full resolution for ARCore intrinsics mapping.
- **Risk 3: Flutter `Texture` orientation/aspect-ratio mismatches across Android OEMs.**
  - *Mitigation:* Explicitly read `CameraCharacteristics.SENSOR_ORIENTATION` and ARCore `transformCoordinates2d` to map normalized landmark coordinates accurately onto the Flutter `CustomPainter` overlay.
