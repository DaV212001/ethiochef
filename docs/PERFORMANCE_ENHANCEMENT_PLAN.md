# EthioChef Performance Enhancement Plan & Baseline Benchmarks

**Branch:** `perf/baseline-benchmarks`  
**Baseline Commit Reference:** `1419d3c` (`development-latest-2026`)  
**Benchmark Suite:** [`test/perf/baseline_benchmark_test.dart`](../test/perf/baseline_benchmark_test.dart)

---

## 1. Executive Summary & Measured Baseline

Before designing optimizations, we built and executed a reproducible benchmark suite (`flutter test --no-pub test/perf/baseline_benchmark_test.dart -r expanded`) and ran static codebase/asset audits across `lib/` and `assets/`.

### 1.1 Baseline Benchmark Results (All 7/7 Passed)

| Area | Benchmark Scenario | Measured Baseline | Target After Optimization |
| :--- | :--- | :--- | :--- |
| **Data Parsing** | Paginated payload (`4x20 = 80` foods, `74.5 KB`) | `46 ms` | `< 15 ms` (offload to `compute()`) |
| **Data Parsing** | Medium payload (`4x250 = 1,000` foods) | `365 ms` (main isolate) | `< 16 ms` main-thread impact |
| **Data Parsing** | Current `limit=1000` ceiling (`4x1,000 = 4,000` foods, `3,605.4 KB`) | **`1,017 ms`** + ~7 MB `Logger` output | Eliminate `limit=1000`; paginate (`limit=15–20`) |
| **Cache Write** | `4x250` synchronous `jsonEncode` on main isolate | `40 ms` | `< 5 ms` main-thread (background isolate + debounced/delta) |
| **2G / High RTT** | 10 parallel GETs @ 150ms RTT (unpooled `http.Client` per call) | `430 ms` | `<= 242 ms` (**-43.7%** via pooled `IOClient`) |
| **Hung / Dead Net** | TCP accept, no bytes sent (no `.timeout()`) | **Stalled > 1,009 ms** (60–120s OS timeout in prod) | Fast-fail in `8s–12s` bounded timeout |
| **Conn Probe** | `InternetConnectionChecker` unreachable host (400ms test cap) | `405 ms` (**10,000 ms** default in prod) | `0 ms` pre-flight blocking; passive OS stream |
| **Widget / Sliver** | `CategoryCarousel` `shrinkWrap` `ListView` (15 categories) | **`15/15` built eagerly (`56 ms`)** | `4/15` built lazily (`18 ms`, **-67.9%**) |
| **Widget / Scroll** | `MealCarousel` (20 items cold / 200 items warm) | `725 ms` cold / `55 ms` warm | `< 200 ms` cold; `<= 16 ms` per scroll frame |

### 1.2 Static Codebase & Asset Audit Findings

| Pattern / Asset | Observed Count / Size | Impact |
| :--- | :--- | :--- |
| `limit=1000` API queries | **17** occurrences | Massive over-fetching, 3.5 MB+ JSON payloads, slow 2G transfers |
| `ErrorUtil.checkConnection()` | **22** occurrences | Opens raw TCP sockets to public DNS (`10s` default timeout) before every API call |
| Unpooled `http.get` / `http.post` | **37** + **31** = **68** occurrences | New TCP/TLS handshake per request; no shared timeout/retry/ETag policy |
| `autoPlay` carousels | **8** occurrences | Continuous animation timers draining battery even when off-screen/low-battery |
| `Timer.periodic` | **4** occurrences | Background wakeups if not lifecycle-paused |
| `print(` / `Logger(` | **581** + **28** occurrences | Synchronous string formatting & stack-trace generation (including inside `Food.fromMealJson`!) |
| Total `assets/` footprint | **88 files / 6,839.9 KB (~6.68 MB)** | `4,298.4 KB` (**62.8%**) is `.ttf` fonts (27 files, only 9 declared in `pubspec.yaml`) |

---

## 2. Scenario-by-Scenario Enhancement Plan

### Scenario A: Low / Unstable Network (2G, High Latency, Packet Loss, Metered Data)

**Root Causes Identified:**
- `MealService` and `FoodService` request `limit=1000` across 17 endpoints.
- `HomeScreen` + `CategoryCarousel` (`shrinkWrap: true`) eagerly trigger 7 `HomeController` calls + *N* `FoodCarousel` category calls + *N* `InlineBannerAd` + 3 Home `BannerAd` calls simultaneously on launch.
- 68 unpooled `http.get`/`http.post` calls perform fresh TCP+TLS handshakes without timeouts.
- `ErrorUtil.checkConnection()` adds a blocking `InternetConnectionChecker().hasConnection` probe before every request.
- `CachedImage` (`FastCachedImage`) fetches full-resolution images without viewport-sized `cacheWidth`/`cacheHeight` or server-side resize parameters.

**Enhancements:**
1. **Centralized `ApiClient` (Pooled `http.Client` + Timeouts + Retries):**
   - Replace direct `http.get`/`http.post` calls with a singleton `ApiClient` wrapping a persistent `IOClient` (HTTP keep-alive, `maxConnectionsPerHost: 6`).
   - Enforce `connectTimeout: 8s`, `receiveTimeout: 12s` (adjustable to `18s` on slow networks).
   - Add bounded exponential backoff with jitter (`maxRetries: 2`, idempotent `GET` only, retrying only `SocketException` / `TimeoutException` / `502` / `503` / `504`).
2. **Eliminate `limit=1000` Over-Fetching:**
   - Paginate `MealService` and `FoodService` endpoints (`limit=15` or `20` initial page), matching `fetchFoodByCategoryIdPaginated`.
   - Deduplicate in-flight `GET` requests by URL+lang key so rapid tab switches or widget rebuilds share the same `Future`.
3. **Staggered / Lazy Home Loading:**
   - Convert `CategoryCarousel` from `ListView.builder(shrinkWrap: true)` to `SliverList.builder` inside `HomeScreen`'s `CustomScrollView` so `FoodCarousel` and `InlineBannerAd` only initialize when scrolled near the viewport (`cacheExtent: 300`).
4. **Conditional Requests & Compression:**
   - Send `Accept-Encoding: gzip` and support `ETag` / `If-None-Match` (or `Last-Modified`) in `ApiClient` cache layer to turn `200 OK` refreshes into `304 Not Modified` (zero body).
5. **Image Bandwidth & Decode Optimization:**
   - Pass `cacheWidth` / `cacheHeight` (scaled by `MediaQuery.devicePixelRatio`) to `CachedImage` / `Image.asset`.
   - Defer off-screen carousel image pre-fetching when on metered/cellular connections.

---

### Scenario B: No Network / Offline & Captive Portal Mode

**Root Causes Identified:**
- `ErrorUtil.checkConnection()` creates a new `InternetConnectionChecker()` per call (10s timeout on captive portals or blocked DNS port 53).
- `HomeController.fetchHomeData()` sets `isLoading.value = true` unconditionally at line 114, even after `loadCachedData()` already populated `categories` and `isLoading.value = false` — causing a loading spinner flash over cached content!
- `FoodCarousel` has no local cache fallback (`FutureBuilder` directly calls `FoodService`), so offline users see `ErrorCard` for every category section even if previously viewed.
- `AdService` and `YoutubeVideoPlayer` attempt network calls even when offline.

**Enhancements:**
1. **Stale-While-Revalidate (SWR) Cache-First Architecture:**
   - In `HomeController.fetchHomeData()`: if cached data is already loaded (`categories.isNotEmpty`), keep `isLoading.value = false` and set a non-blocking `isRefreshing.value = true` indicator instead of replacing the screen with `Loading()`.
   - Add disk-backed SWR caching (`GetStorage` or lightweight `hive_ce` box with TTL metadata, e.g., `staleAfter: 15m`, `maxAge: 7d`) for `FoodCarousel` category lists and recipe details.
2. **Passive Connectivity State + Fast-Fail:**
   - Remove per-call `ErrorUtil.checkConnection()` from all 22 service methods.
   - Maintain a single reactive `ConnectivityService` (listening to OS connectivity changes + tracking recent request failures) so offline UI banners appear immediately without blocking calls on DNS probes.
3. **Graceful Offline Degradation:**
   - Show a subtle persistent "Offline — showing saved recipes" banner instead of blocking `ErrorCard`s whenever cached data exists.
   - Skip AdMob & YouTube stream resolution immediately when offline; display cached `CachedImage` thumbnail with an offline badge on `YoutubeVideoPlayer`.

---

### Scenario C: Low Battery, Power-Saver Mode & Thermal Throttling

**Root Causes Identified:**
- 8 `autoPlay` carousels (`AdsCarousel`, `SecondAdsCarousel`, `ContestantsCarousel`, etc.) continuously tick animation frames and page transitions even when the app is backgrounded, scrolled off-screen, or the device is in Battery Saver mode.
- 4 `Timer.periodic` instances and `HomeScreen`'s uncancelled `NotificationScheduled.onNotifications.stream.listen(...)` keep resources active.
- `YoutubeVideoPlayer` eagerly initializes `PodPlayerController` in `initState()` before the user taps play, spinning up native media codecs and network buffers.
- `HomeScreen` loads 3 `BannerAd`s + *N* `InlineBannerAd`s simultaneously; ad SDK webviews/timers are a major battery consumer.

**Enhancements:**
1. **Battery-Aware & Lifecycle-Aware Carousels:**
   - Pause `CarouselSlider` `autoPlay` when:
     - `AppLifecycleState != resumed` (via `WidgetsBindingObserver`),
     - The widget is off-screen (visibility check / `TickerMode`), or
     - Device Power Saver / Low Battery mode is active (`battery_plus` / platform channel `PowerManager.isPowerSaveMode`).
2. **Lazy Video Initialization (Tap-to-Load):**
   - In `YoutubeVideoPlayer`, render the cached thumbnail + play button first; initialize `PodPlayerController` only when the user taps play. Dispose controller on route push / background.
3. **Ad Throttling & Lifecycle Cleanup:**
   - Cap active `InlineBannerAd` instances per screen (e.g., max 2–3 in-feed slots rather than 1 per category) and pause/suppress background ad refreshes in Low Power mode.
4. **Fix Stream & Timer Leaks:**
   - Store and cancel `StreamSubscription` in `HomeScreen.dispose()`.
   - Audit all 4 `Timer.periodic` usages to ensure cancellation on `dispose()` and pause on `AppLifecycleState.paused`.

---

### Scenario D: Low-End Devices (Constrained RAM, CPU, & Frame Drops / Jank)

**Root Causes Identified:**
- `Food.fromMealJson` calls `Logger().d(...)` on every single food item (1,000–4,000 stack-trace logs on home load).
- 581 `print(` calls across `lib/` execute string interpolation even in release builds.
- `HomeController` runs `jsonDecode` and `jsonEncode` synchronously on the main UI isolate.
- `CategoryCard` wraps every item in `StatefulWidget` + `LayoutBuilder`, triggering extra layout passes during fast horizontal flings.

**Enhancements:**
1. **Zero-Cost Release Logging:**
   - Remove `Logger().d(...)` from `Food.fromMealJson` and all model factories immediately.
   - Replace `print(` with `kDebugMode`-guarded logging (`if (kDebugMode) debugPrint(...)`).
2. **Background Isolate Parsing (`compute`):**
   - Offload `jsonDecode` + model list mapping for payloads > 20 KB to `compute()` (Dart background isolate).
   - Debounce/coalesce cache writes and serialize off the UI thread.
3. **Widget Tree & Image Memory Discipline:**
   - Replace `LayoutBuilder` inside `CategoryCard` with fixed/parent-driven constraints (`AspectRatio` / `SizedBox`) where height is already bounded by `MealCarousel` (`itemExtent: 175`, height `220`).
   - Add `RepaintBoundary` around heavy cards and video thumbnails.
   - Configure `PaintingBinding.instance.imageCache.maximumSizeBytes` (e.g., `50 << 20` on low-RAM devices) and cap `FastCachedImage` disk cache size.

---

### Scenario E: Cold Start & App Bundle / Asset Optimization

**Root Causes Identified:**
- `main.dart` sequentially `await`s `AdService.loadCachedAdUnits()`, `FastCachedImageConfig.init()`, `Firebase.initializeApp()`, `FlutterLocalNotificationsPlugin`, `requestAlarmPermission()`, `GetStorage.init()`, and `ConfigPreference.init()` before calling `runApp()`.
- `assets/fonts/` contains **27 `.ttf` files (`4,298.4 KB`)**, including 2 variable fonts (`779.5 KB`) and 18 static weights not declared in `pubspec.yaml`.

**Enhancements:**
1. **Parallelize & Defer Startup Initialization:**
   - Run independent storage/cache initializations in `Future.wait([...])` (`GetStorage.init()`, `ConfigPreference.init()`, `FastCachedImageConfig.init()`, `AdService.loadCachedAdUnits()`).
   - Defer `MobileAds.instance.initialize()`, `requestAlarmPermission()`, and `tz.initializeTimeZones()` until after the first frame (`WidgetsBinding.instance.addPostFrameCallback`).
2. **Prune Unused Assets & Compress PNGs:**
   - Remove the 18 unused `.ttf` font files from `assets/fonts/` (saving **~3.0 MB** from repo/bundle if bundled).
   - Convert large PNGs (`sign_up_image.png` `292.8 KB`, `sign_in_image.png` `270.0 KB`) to WebP (`~60-80%` smaller).

---

## 3. Prioritized Implementation Roadmap & Verification Gates

| Phase | Scope | Key Deliverables | Verification Benchmark Gate |
| :--- | :--- | :--- | :--- |
| **Phase 1 (Quick Wins)** | Zero-risk high-impact fixes | Remove `Logger()` in `Food.fromMealJson`; guard `print()`; fix `HomeController.isLoading` cache flash; add `Future.wait` in `main.dart` | Re-run `baseline_benchmark_test.dart`: `4x1000` parse drops from `1,017 ms` to `< 150 ms` |
| **Phase 2 (Network & Offline)** | Resilient `ApiClient` & SWR | Pooled `IOClient`, explicit timeouts/retries, remove `ErrorUtil.checkConnection()`, paginate `limit=20`, SWR cache for categories | `NET_2G` <= `250 ms`; `NET_HUNG` fast-fails at timeout; offline cold start renders cached Home in `< 100 ms` |
| **Phase 3 (UI & Slivers)** | Lazy rendering & scroll smoothness | `SliverList.builder` in `CategoryCarousel`; remove `Scaffold` in `FoodCarousel`; remove `LayoutBuilder` in `CategoryCard`; `cacheWidth` on `CachedImage` | `SLIVER` initial build <= `4/15` sections; 60fps scroll on TECNO KJ6 (`flutter drive` / DevTools) |
| **Phase 4 (Battery & Bundle)** | Power & APK size | Pause `autoPlay` on background/power-saver; tap-to-load `YoutubeVideoPlayer`; cancel stream/timers; prune unused `.ttf` & WebP images | `flutter build apk --analyze-size` reduction >= `3 MB`; 0 leaked timers/streams |
