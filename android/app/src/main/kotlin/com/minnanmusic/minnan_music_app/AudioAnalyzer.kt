package com.minnanmusic.minnan_music_app

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.ln
import kotlin.math.log2
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/** 带错误码的异常，Dart 侧按 code 翻译成人话 */
class AnalysisError(val code: String, override val message: String) : Exception(message)

/**
 * 闽南音乐听辨引擎（Android 版）。
 *
 * 流程：
 *  解码 → 单声道重采样到 22.05k → 分帧(2048/hop512) → 加窗 → FFT
 *      → 逐帧 YIN 求基频（音高曲线）
 *      → 逐帧把幅度谱折成 12 音级（色谱）
 *      → 色谱与五声/七声模板相关 → 主音 + 音阶类型
 *      → 主音音名映射四管门
 *      → 频谱通量包络自相关 → BPM
 *      → 特征汇总（低频占比/谐波性/起音密度/质心/颤音率）→ 乐器规则打分
 *
 * 说明：V1 的乐器识别是"可解释的规则打分"，不是神经网络。
 * 好处是不用打包模型、手机上几秒出结果、每条结论都能给出依据；
 * 代价是准确率有限（多件乐器同奏时会混淆），V2 换训练模型。
 */
class AudioAnalyzer(private val isCancelled: () -> Boolean) {

    companion object {
        const val SR = 22050          // 分析采样率
        const val FRAME = 2048        // 帧长 ≈92.9ms
        const val HOP = 512           // 帧移 ≈23.2ms，重叠 75%
        const val F0_MIN = 65.0       // 低于此视为噪声（C2 以下）
        const val F0_MAX = 1200.0     // 高于此不可靠
        const val SPECTRUM_BINS = 48  // 回传给 Dart 画图的频谱点数
        const val CURVE_POINTS = 420  // 回传给 Dart 画音高曲线的点数
    }

    // ---------------- 对外入口 ----------------

    fun analyze(path: String): Map<String, Any> {
        val pcm = decodeToMono(path)
        val totalSec = pcm.size.toDouble() / SR
        if (totalSec < 3.0) {
            throw AnalysisError("TOO_SHORT", "音频只有 ${"%.1f".format(totalSec)} 秒，至少要 3 秒")
        }

        val frameCount = ((pcm.size - FRAME) / HOP) + 1
        if (frameCount < 4) throw AnalysisError("TOO_SHORT", "有效帧太少")

        val f0Series = DoubleArray(frameCount)
        val chroma = DoubleArray(12)
        val avgSpec = DoubleArray(FRAME / 2)
        val flux = DoubleArray(frameCount)
        var prevMag: DoubleArray? = null

        // 预分配 FFT 缓冲，避免每帧 new
        val re = DoubleArray(FRAME)
        val im = DoubleArray(FRAME)
        val frame = FloatArray(FRAME)

        var harmonicSum = 0.0
        var harmonicCount = 0
        var centroidSum = 0.0
        var lowSum = 0.0
        var highSum = 0.0
        var totalSum = 0.0
        var flatSum = 0.0

        val freqs = DoubleArray(FRAME / 2) { it.toDouble() * SR / FRAME }

        for (f in 0 until frameCount) {
            if (isCancelled()) throw AnalysisError("CANCELLED", "分析已取消")
            val off = f * HOP
            if (off + FRAME > pcm.size) break

            for (i in 0 until FRAME) frame[i] = pcm[off + i]

            // YIN 用原始帧（不加窗，加窗会污染自相关）
            f0Series[f] = yinPitch(frame)

            // FFT 用加窗帧
            for (i in 0 until FRAME) {
                val w = 0.5 - 0.5 * cos(2.0 * PI * i / (FRAME - 1)) // 汉宁窗
                re[i] = frame[i] * w
                im[i] = 0.0
            }
            fft(re, im)

            val mag = DoubleArray(FRAME / 2)
            for (k in 0 until FRAME / 2) mag[k] = sqrt(re[k] * re[k] + im[k] * im[k])
            for (k in 0 until FRAME / 2) avgSpec[k] += mag[k]

            // 色谱：把 60–2000Hz 的每个 bin 按音级归并
            for (k in 1 until FRAME / 2) {
                val fr = freqs[k]
                if (fr < 60.0 || fr > 2000.0) continue
                val pc = pitchClassOf(fr)
                chroma[pc] += mag[k]
            }

            // 频谱质心 / 能量分布 / 平坦度
            var msum = 0.0
            var mcent = 0.0
            var lowE = 0.0
            var highE = 0.0
            var logSum = 0.0
            for (k in 1 until FRAME / 2) {
                val m = mag[k]
                val fr = freqs[k]
                msum += m
                mcent += m * fr
                if (fr < 500.0) lowE += m
                if (fr in 2000.0..8000.0) highE += m
                logSum += ln(m + 1e-12)
            }
            if (msum > 1e-9) {
                centroidSum += mcent / msum
                lowSum += lowE
                highSum += highE
                totalSum += msum
                val arith = msum / (FRAME / 2 - 1)
                val geo = kotlin.math.exp(logSum / (FRAME / 2 - 1))
                flatSum += (geo / (arith + 1e-12)).coerceIn(0.0, 1.0)
            }

            // 谐波性：基频的 2/3/4 倍频处能量占比
            val f0 = f0Series[f]
            if (f0 > 0) {
                var hSum = 0.0
                var allSum = 0.0
                for (k in 1 until FRAME / 2) allSum += mag[k]
                for (h in 2..4) {
                    val target = f0 * h
                    val bin = (target * FRAME / SR).roundToInt()
                    if (bin in 1 until FRAME / 2 - 1) {
                        hSum += max(mag[bin - 1], max(mag[bin], mag[bin + 1]))
                    }
                }
                if (allSum > 1e-9) {
                    harmonicSum += (hSum / allSum).coerceIn(0.0, 1.0)
                    harmonicCount++
                }
            }

            // 频谱通量（起音包络）
            if (prevMag != null) {
                var s = 0.0
                for (k in 1 until FRAME / 2) {
                    val d = mag[k] - prevMag[k]
                    if (d > 0) s += d
                }
                flux[f] = s
            }
            prevMag = mag
        }

        val validFrames = f0Series.count { it > 0 }
        val voicedRatio = validFrames.toDouble() / max(frameCount, 1)

        // 归一化色谱
        val chromaSum = chroma.sum()
        if (chromaSum > 0) for (i in 0..11) chroma[i] /= chromaSum

        // 平均谱，降采样到 SPECTRUM_BINS
        for (k in 0 until FRAME / 2) avgSpec[k] /= max(frameCount, 1)
        val specOut = ArrayList<Double>(SPECTRUM_BINS)
        val group = max(1, (FRAME / 2) / SPECTRUM_BINS)
        var idx = 0
        while (idx < FRAME / 2 - group) {
            var s = 0.0
            for (j in 0 until group) s += avgSpec[idx + j]
            specOut.add(s / group)
            idx += group
        }

        // 主音 + 音阶 + 管门
        val (tonic, scaleType, menGuess, menConf) = judgeKey(chroma)

        // BPM
        val tempo = estimateTempo(flux, frameCount)

        // 特征汇总
        val voicedF0 = f0Series.filter { it > 0 }
        val f0Mean = if (voicedF0.isEmpty()) 0.0 else voicedF0.average()
        val f0Std = if (voicedF0.isEmpty()) 0.0 else {
            val m = voicedF0.average()
            sqrt(voicedF0.sumOf { (it - m) * (it - m) } / voicedF0.size)
        }
        val vibrato = estimateVibratoRate(f0Series)
        val onsets = countOnsets(flux, frameCount)
        val onsetPerSec = onsets / max(totalSec, 0.1)

        val features = Features(
            voicedRatio = voicedRatio,
            harmonicity = if (harmonicCount == 0) 0.0 else harmonicSum / harmonicCount,
            centroid = if (frameCount == 0) 0.0 else centroidSum / frameCount,
            lowRatio = if (totalSum < 1e-9) 0.0 else lowSum / totalSum,
            highRatio = if (totalSum < 1e-9) 0.0 else highSum / totalSum,
            flatness = if (frameCount == 0) 0.0 else flatSum / frameCount,
            onsetPerSec = onsetPerSec,
            f0Mean = f0Mean,
            f0Std = f0Std,
            vibratoRate = vibrato,
            durationSec = totalSec,
        )

        // 音高曲线降采样后回传（原始帧数太多，画不动）
        val (curveF0, curveT) = downsampleCurve(f0Series, frameCount)

        return mapOf(
            "duration_sec" to totalSec,
            "f0" to curveF0,
            "f0_time" to curveT,
            "chroma" to chroma.toList(),
            "spectrum" to specOut,
            "tempo" to tempo,
            "tonic" to tonic,
            "scale_type" to scaleType,
            "men_guess" to menGuess,
            "men_confidence" to menConf,
            "instruments" to scoreInstruments(features),
        )
    }

    // ---------------- 解码 ----------------

    /**
     * 把任意音频文件解成 22.05kHz 单声道 FloatArray。
     *
     * 为什么不用 MediaPlayer/SoundPool：那两个只播放，拿不到采样数据。
     * MediaExtractor 拆容器 + MediaCodec 解码，才是拿 PCM 的正路。
     */
    private fun decodeToMono(path: String): FloatArray {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(path)
        } catch (e: Exception) {
            throw AnalysisError("DECODE_FAILED", "打不开音频文件：${e.message}")
        }

        var trackIndex = -1
        var format: MediaFormat? = null
        for (i in 0 until extractor.trackCount) {
            val f = extractor.getTrackFormat(i)
            val mime = f.getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith("audio/")) {
                trackIndex = i
                format = f
                break
            }
        }
        if (trackIndex < 0 || format == null) {
            extractor.release()
            throw AnalysisError("NO_AUDIO_STREAM", "这个文件里没有音轨")
        }
        extractor.selectTrack(trackIndex)

        var srcRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        var srcCh = if (format.containsKey(MediaFormat.KEY_CHANNEL_COUNT))
            format.getInteger(MediaFormat.KEY_CHANNEL_COUNT) else 1
        val mime = format.getString(MediaFormat.KEY_MIME)!!

        val codec: MediaCodec
        try {
            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(format, null, null, 0)
            codec.start()
        } catch (e: Exception) {
            extractor.release()
            throw AnalysisError("DECODE_FAILED", "解码器初始化失败（$mime）：${e.message}")
        }

        val bos = ByteArrayOutputStream(1 shl 20)
        val info = MediaCodec.BufferInfo()
        var sawEos = false
        var loops = 0

        while (!sawEos) {
            if (isCancelled()) break
            loops++
            if (loops > 2_000_000) break // 防御死循环

            val inIdx = codec.dequeueInputBuffer(10_000)
            if (inIdx >= 0) {
                val buf = codec.getInputBuffer(inIdx)
                val size = if (buf != null) extractor.readSampleData(buf, 0) else -1
                if (size < 0) {
                    codec.queueInputBuffer(
                        inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM
                    )
                    sawEos = true
                } else {
                    codec.queueInputBuffer(inIdx, 0, size, extractor.sampleTime, 0)
                    extractor.advance()
                }
            }

            var outIdx = codec.dequeueOutputBuffer(info, 10_000)
            while (outIdx >= 0) {
                val ob = codec.getOutputBuffer(outIdx)
                if (ob != null && info.size > 0) {
                    ob.position(info.offset)
                    ob.limit(info.offset + info.size)
                    val chunk = ByteArray(info.size)
                    ob.get(chunk)
                    bos.write(chunk)
                }
                codec.releaseOutputBuffer(outIdx, false)
                outIdx = codec.dequeueOutputBuffer(info, 0)
            }
            if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                val nf = codec.outputFormat
                if (nf.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                    srcRate = nf.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                }
                if (nf.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                    srcCh = nf.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                }
            }
        }

        try {
            codec.stop()
        } catch (_: Exception) {
        }
        codec.release()
        extractor.release()

        val bytes = bos.toByteArray()
        if (bytes.size < 1024) throw AnalysisError("DECODE_FAILED", "解码后没有音频数据")
        return pcm16ToMonoResampled(bytes, srcRate, max(srcCh, 1))
    }

    private fun pcm16ToMonoResampled(bytes: ByteArray, srcRate: Int, ch: Int): FloatArray {
        val shortCount = bytes.size / 2
        val shorts = ShortArray(shortCount)
        ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer().get(shorts)

        val frames = shortCount / ch
        if (frames <= 0) return FloatArray(0)

        val mono = FloatArray(frames)
        for (i in 0 until frames) {
            var acc = 0f
            for (c in 0 until ch) acc += shorts[i * ch + c] / 32768f
            mono[i] = acc / ch
        }
        if (srcRate == SR) return mono

        val ratio = srcRate.toDouble() / SR
        val outLen = (frames / ratio).toInt()
        val out = FloatArray(outLen)
        for (i in 0 until outLen) {
            val pos = i * ratio
            val i0 = min(pos.toInt(), frames - 1)
            val i1 = min(i0 + 1, frames - 1)
            val frac = (pos - i0).toFloat()
            out[i] = mono[i0] * (1 - frac) + mono[i1] * frac
        }
        return out
    }

    // ---------------- FFT（迭代基 2） ----------------

    private fun fft(re: DoubleArray, im: DoubleArray) {
        val n = re.size
        var j = 0
        for (i in 1 until n) {
            var bit = n shr 1
            while (j and bit != 0) {
                j = j xor bit
                bit = bit shr 1
            }
            j = j or bit
            if (i < j) {
                val tr = re[i]; re[i] = re[j]; re[j] = tr
                val ti = im[i]; im[i] = im[j]; im[j] = ti
            }
        }
        var len = 2
        while (len <= n) {
            val ang = -2.0 * PI / len
            val wr = cos(ang)
            val wi = sin(ang)
            var i = 0
            while (i < n) {
                var cr = 1.0
                var ci = 0.0
                for (k in 0 until len / 2) {
                    val a = i + k
                    val b = a + len / 2
                    val vr = re[b] * cr - im[b] * ci
                    val vi = re[b] * ci + im[b] * cr
                    re[b] = re[a] - vr
                    im[b] = im[a] - vi
                    re[a] += vr
                    im[a] += vi
                    val ncr = cr * wr - ci * wi
                    ci = cr * wi + ci * wr
                    cr = ncr
                }
                i += len
            }
            len = len shl 1
        }
    }

    // ---------------- YIN 基频估计 ----------------

    /**
     * YIN：先算差分函数 d(tau)，再做累积均值归一化，最后取第一个
     * 低于阈值的谷底（避免把 2 倍频当成基频——这是纯自相关法的老毛病）。
     */
    private fun yinPitch(frame: FloatArray): Double {
        val n = frame.size
        val half = n / 2
        val tauMin = max(2, (SR / F0_MAX).toInt())
        val tauMax = min(half - 1, (SR / F0_MIN).toInt())

        val d = DoubleArray(tauMax + 1)
        for (tau in 1..tauMax) {
            var s = 0.0
            var i = 0
            while (i < half) {
                val diff = frame[i] - frame[i + tau]
                s += diff * diff
                i++
            }
            d[tau] = s
        }

        val cmnd = DoubleArray(tauMax + 1)
        cmnd[0] = 1.0
        var running = 0.0
        for (tau in 1..tauMax) {
            running += d[tau]
            cmnd[tau] = if (running <= 1e-12) 1.0 else d[tau] * tau / running
        }

        val threshold = 0.16
        var best = -1
        var tau = tauMin
        while (tau <= tauMax) {
            if (cmnd[tau] < threshold) {
                while (tau + 1 <= tauMax && cmnd[tau + 1] < cmnd[tau]) tau++
                best = tau
                break
            }
            tau++
        }
        if (best < 0) {
            var minV = 1.0
            var arg = -1
            for (t in tauMin..tauMax) {
                if (cmnd[t] < minV) {
                    minV = cmnd[t]
                    arg = t
                }
            }
            if (arg < 0 || minV > 0.45) return 0.0
            best = arg
        }

        // 抛物线插值，把整数延迟细化成小数，音高才够准
        if (best > 1 && best < tauMax) {
            val y0 = cmnd[best - 1]
            val y1 = cmnd[best]
            val y2 = cmnd[best + 1]
            val denom = 2.0 * (2.0 * y1 - y2 - y0)
            if (abs(denom) > 1e-12) {
                val shift = (y2 - y0) / denom
                if (abs(shift) < 1.0) {
                    val hz = SR / (best + shift)
                    return if (hz in F0_MIN..F0_MAX) hz else 0.0
                }
            }
        }
        val hz = SR.toDouble() / best
        return if (hz in F0_MIN..F0_MAX) hz else 0.0
    }

    // ---------------- 调式判定 ----------------

    private fun pitchClassOf(hz: Double): Int {
        val midi = 69.0 + 12.0 * log2(hz / 440.0)
        val pc = (midi.roundToInt() % 12 + 12) % 12
        return pc
    }

    private val noteNames = listOf("C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B")

    // 五声（宫商角徵羽）与七声（加清角、变宫）的相对音级模板
    private val pentatonic = intArrayOf(0, 2, 4, 7, 9)
    private val heptatonic = intArrayOf(0, 2, 4, 5, 7, 9, 11)

    /**
     * 12 个候选主音逐一带入模板算相关度，取最高的一组。
     * 同时比较"五声解释"与"七声解释"哪个更能解释这份色谱。
     */
    private fun judgeKey(chroma: DoubleArray): KeyResult {
        if (chroma.sum() <= 1e-9) return KeyResult("?", "未知", "待定", 0.0)

        var bestScore = -1.0
        var bestTonic = 0
        var bestIsPent = true
        var bestTemplateCoverage = 0.0

        for (tonic in 0..11) {
            // 五声：主音 + 模板音级上的能量
            var pentIn = 0.0
            var pentOut = 0.0
            for (pc in 0..11) {
                val rel = ((pc - tonic) % 12 + 12) % 12
                if (pentatonic.contains(rel)) pentIn += chroma[pc] else pentOut += chroma[pc]
            }
            // 七声
            var heptIn = 0.0
            var heptOut = 0.0
            for (pc in 0..11) {
                val rel = ((pc - tonic) % 12 + 12) % 12
                if (heptatonic.contains(rel)) heptIn += chroma[pc] else heptOut += chroma[pc]
            }
            // 用"模板内能量占比"作为解释力，五声门槛更高（5/12），
            // 所以加一个惩罚项避免五声永远赢
            val pentScore = pentIn - pentOut * 1.6
            val heptScore = heptIn - heptOut * 1.0 - 0.05 // 七声音阶本身更容易覆盖能量，稍作抑制

            if (pentScore > bestScore) {
                bestScore = pentScore
                bestTonic = tonic
                bestIsPent = true
                bestTemplateCoverage = pentIn
            }
            if (heptScore > bestScore) {
                bestScore = heptScore
                bestTonic = tonic
                bestIsPent = false
                bestTemplateCoverage = heptIn
            }
        }

        val tonicName = noteNames[bestTonic]
        val scaleType = if (bestIsPent) "五声" else "七声"
        // 置信度：主音能量占比 + 模板覆盖率
        val tonicEnergy = chroma[bestTonic]
        val conf = (tonicEnergy * 0.5 + bestTemplateCoverage * 0.5).coerceIn(0.0, 1.0)

        val men = when (tonicName) {
            "D" -> "正空门"
            "C" -> "倍思管"
            "F" -> "五六四工"
            "G" -> "毛一管"
            else -> "待定"
        }
        return KeyResult(tonicName, scaleType, men, if (men == "待定") conf * 0.6 else conf)
    }

    private data class KeyResult(
        val tonic: String,
        val scaleType: String,
        val men: String,
        val confidence: Double
    )

    // ---------------- 节拍 ----------------

    /**
     * 频谱通量包络做自相关，在 60–200 BPM 范围找第一个明显峰。
     * 这个方法对稳定的节拍（拍板、鼓）很灵，对散板（南音常见）会给出低置信值，
     * 所以界面上速度只作参考展示，不做硬判断。
     */
    private fun estimateTempo(flux: DoubleArray, frameCount: Int): Double {
        if (frameCount < 16) return 0.0
        val fps = SR.toDouble() / HOP // ≈43.07 帧/秒

        // 去均值
        val mean = flux.average()
        val x = DoubleArray(frameCount) { flux[it] - mean }

        val minLag = (fps * 60.0 / 200.0).roundToInt() // 200BPM
        val maxLag = (fps * 60.0 / 60.0).roundToInt()  // 60BPM
        if (maxLag >= frameCount) return 0.0

        var bestLag = -1
        var bestVal = 0.0
        for (lag in minLag..min(maxLag, frameCount - 2)) {
            var s = 0.0
            var i = 0
            while (i + lag < frameCount) {
                s += x[i] * x[i + lag]
                i++
            }
            s /= (frameCount - lag)
            if (s > bestVal) {
                bestVal = s
                bestLag = lag
            }
        }
        if (bestLag <= 0 || bestVal <= 1e-9) return 0.0
        return 60.0 * fps / bestLag
    }

    /** 起音个数：通量超过动态阈值的局部峰 */
    private fun countOnsets(flux: DoubleArray, frameCount: Int): Int {
        if (frameCount < 3) return 0
        val mean = flux.average()
        val std = sqrt(flux.sumOf { (it - mean) * (it - mean) } / frameCount)
        val thr = mean + std * 1.2
        var c = 0
        for (i in 1 until frameCount - 1) {
            if (flux[i] > thr && flux[i] >= flux[i - 1] && flux[i] > flux[i + 1]) c++
        }
        return c
    }

    /** 颤音率：逐个有声段内，基频相对段均值的过零次数折算成频率（人声 4–8Hz，箫较慢） */
    private fun estimateVibratoRate(f0: DoubleArray): Double {
        val fps = SR.toDouble() / HOP
        var cycles = 0.0
        var secs = 0.0
        var i = 0
        while (i < f0.size) {
            if (f0[i] > 0) {
                var j = i
                while (j < f0.size && f0[j] > 0) j++
                val len = j - i
                if (len >= 8) {
                    var sum = 0.0
                    for (k in i until j) sum += f0[k]
                    val m = sum / len
                    if (m > 0) {
                        var crossings = 0
                        var prev = 0
                        for (k in i until j) {
                            val sign = if (f0[k] - m > 0) 1 else -1
                            if (prev != 0 && sign != prev) crossings++
                            prev = sign
                        }
                        cycles += crossings / 2.0
                        secs += len / fps
                    }
                }
                i = j
            } else {
                i++
            }
        }
        if (secs < 0.2) return 0.0
        return (cycles / secs).coerceIn(0.0, 20.0)
    }

    // ---------------- 乐器打分 ----------------

    private data class Features(
        val voicedRatio: Double,
        val harmonicity: Double,
        val centroid: Double,
        val lowRatio: Double,
        val highRatio: Double,
        val flatness: Double,
        val onsetPerSec: Double,
        val f0Mean: Double,
        val f0Std: Double,
        val vibratoRate: Double,
        val durationSec: Double,
    )

    /**
     * 规则打分。每个乐器的特征倾向来自乐器声学常识：
     *  洞箫   —— 单音持续、低频为主、谐波强、起音少、几乎不颤
     *  二弦   —— 音区偏高、持续性强、谐波强、有揉弦（颤音 3–6Hz）
     *  琵琶   —— 起音密集、瞬态强、频谱质心高、高频多
     *  三弦   —— 音区偏低、起音中等、低频厚
     *  拍板   —— 宽带噪声性、无稳定音高、极强瞬态但极稀疏
     *  人声   —— 中频、颤音明显、谐波强、有较长乐句
     */
    private fun scoreInstruments(f: Features): List<Map<String, Any>> {
        val list = ArrayList<Pair<String, Double>>()
        val ev = HashMap<String, String>()

        // 洞箫
        run {
            var s = 0.0
            if (f.voicedRatio > 0.55) s += 0.25
            if (f.harmonicity > 0.45) s += 0.18
            if (f.lowRatio > 0.42) s += 0.18
            if (f.onsetPerSec < 1.8) s += 0.15
            if (f.vibratoRate < 4.0) s += 0.1
            if (f.centroid < 1500) s += 0.08
            s = s.coerceIn(0.0, 1.0)
            list.add("洞箫" to s)
            ev["洞箫"] = "音高稳定（有声帧 ${(f.voicedRatio * 100).roundToInt()}%）· 谐波强 · 低频为主 · 起音稀疏"
        }

        // 二弦
        run {
            var s = 0.0
            if (f.f0Mean > 280) s += 0.22
            if (f.harmonicity > 0.4) s += 0.18
            if (f.voicedRatio > 0.5) s += 0.18
            if (f.vibratoRate in 2.5..8.0) s += 0.18
            if (f.onsetPerSec in 1.0..6.0) s += 0.1
            s = s.coerceIn(0.0, 1.0)
            list.add("二弦" to s)
            ev["二弦"] = "基频居中偏高（均值 ${f.f0Mean.roundToInt()}Hz）· 有揉弦起伏"
        }

        // 琵琶
        run {
            var s = 0.0
            if (f.onsetPerSec > 2.2) s += 0.24
            if (f.centroid > 1300) s += 0.2
            if (f.highRatio > 0.18) s += 0.16
            if (f.flatness > 0.04) s += 0.12
            if (f.f0Std > 40) s += 0.1
            s = s.coerceIn(0.0, 1.0)
            list.add("琵琶" to s)
            ev["琵琶"] = "起音密集（${"%.1f".format(f.onsetPerSec)} 次/秒）· 高频瞬态明显"
        }

        // 三弦
        run {
            var s = 0.0
            if (f.f0Mean in 100.0..300.0) s += 0.25
            if (f.lowRatio > 0.5) s += 0.2
            if (f.onsetPerSec in 1.5..5.0) s += 0.15
            if (f.harmonicity in 0.2..0.7) s += 0.12
            if (f.centroid < 1200) s += 0.1
            s = s.coerceIn(0.0, 1.0)
            list.add("三弦" to s)
            ev["三弦"] = "低频厚实（均值 ${f.f0Mean.roundToInt()}Hz）· 中密起音"
        }

        // 拍板
        run {
            var s = 0.0
            if (f.voicedRatio < 0.35) s += 0.28
            if (f.flatness > 0.08) s += 0.24
            if (f.onsetPerSec < 2.5) s += 0.15
            if (f.harmonicity < 0.3) s += 0.15
            if (f.highRatio > 0.15) s += 0.12
            s = s.coerceIn(0.0, 1.0)
            list.add("拍板" to s)
            ev["拍板"] = "音高不稳定（有声帧 ${(f.voicedRatio * 100).roundToInt()}%）· 宽带瞬态 · 谐波弱"
        }

        // 人声
        run {
            var s = 0.0
            if (f.vibratoRate in 4.0..8.0) s += 0.26
            if (f.f0Mean in 110.0..450.0) s += 0.2
            if (f.harmonicity > 0.35) s += 0.18
            if (f.voicedRatio > 0.5) s += 0.16
            if (f.centroid in 600.0..2200.0) s += 0.1
            s = s.coerceIn(0.0, 1.0)
            list.add("人声（唱）" to s)
            ev["人声（唱）"] = "颤音 ${"%.1f".format(f.vibratoRate)}Hz · 基频 ${f.f0Mean.roundToInt()}Hz · 乐句连贯"
        }

        // 排序、过滤、归一化：只留前 4 个，低于 0.3 的视为无证据
        val sorted = list.sortedByDescending { it.second }.take(4)
        val out = ArrayList<Map<String, Any>>()
        for ((name, score) in sorted) {
            if (score < 0.3) continue
            out.add(
                mapOf(
                    "name" to name,
                    "score" to score,
                    "evidence" to (ev[name] ?: "")
                )
            )
        }
        return out
    }

    // ---------------- 曲线降采样 ----------------

    private fun downsampleCurve(f0: DoubleArray, frameCount: Int): Pair<List<Double>, List<Double>> {
        val hop = max(1, frameCount / CURVE_POINTS)
        val fps = SR.toDouble() / HOP
        val vals = ArrayList<Double>(CURVE_POINTS + 1)
        val times = ArrayList<Double>(CURVE_POINTS + 1)
        var i = 0
        while (i < frameCount) {
            // 一个桶里取"非零帧的中位数"，比取平均值更不容易被离群值带偏
            val bucket = ArrayList<Double>(hop)
            for (j in i until min(i + hop, frameCount)) {
                if (f0[j] > 0) bucket.add(f0[j])
            }
            val v = if (bucket.isEmpty()) 0.0 else bucket.sorted()[bucket.size / 2]
            vals.add(v)
            times.add(i / fps)
            i += hop
        }
        return vals to times
    }
}
