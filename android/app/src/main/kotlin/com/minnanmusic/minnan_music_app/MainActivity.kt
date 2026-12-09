package com.minnanmusic.minnan_music_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors

/**
 * Flutter 与原生听辨引擎的桥。
 *
 * 通道名必须与 Dart 侧 lib/services/analysis_service.dart 里的常量一致：
 *   "minnan/analysis"
 *
 * 分析在线程池里跑（单线程串行，避免两次分析抢 CPU），
 * 结果通过主线程回传，因为 Flutter 的 MethodChannel 结果必须在主线程回。
 */
class MainActivity : FlutterActivity() {

    private val channelName = "minnan/analysis"
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var cancelled = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "analyzeFile" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("BAD_ARGS", "缺少 path 参数", null)
                            return@setMethodCallHandler
                        }
                        cancelled = false
                        worker.execute {
                            try {
                                val analyzer = AudioAnalyzer { cancelled }
                                val json = analyzer.analyze(path)
                                main.post { result.success(json) }
                            } catch (e: AnalysisError) {
                                main.post { result.error(e.code, e.message, null) }
                            } catch (e: Throwable) {
                                main.post {
                                    result.error(
                                        "ANALYZE_FAILED",
                                        e.message ?: e.toString(),
                                        null
                                    )
                                }
                            }
                        }
                    }
                    "cancel" -> {
                        cancelled = true
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        worker.shutdownNow()
        super.onDestroy()
    }
}
