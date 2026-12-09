import AVFoundation
import Flutter

/// 带错误码的异常，Dart 侧按 code 翻译成人话
struct AnalysisError: Error {
    let code: String
    let message: String
}

/// 闽南音乐听辨引擎（iOS 版）。
///
/// 算法与 Android 版逐行对齐（解码 → 22050 单声道 → 2048/512 分帧 →
/// 汉宁窗 FFT → YIN 基频 → 色谱 → 调式/管门 → 通量自相关求 BPM → 乐器规则打分）。
///
/// 刻意不用 Accelerate 的 vDSP_fft_zrip：它对实数 FFT 有 2 倍缩放约定，
/// 两端口径不一致会让同一段音频在安卓和苹果上给出不同结果。
/// 手写基 2 FFT 的 2048 点在手机上足够快，还能保证两端一致。
final class AudioAnalyzer {

    static let SR: Double = 22050
    static let FRAME = 2048
    static let HOP = 512
    static let F0_MIN = 65.0
    static let F0_MAX = 1200.0
    static let SPECTRUM_BINS = 48
    static let CURVE_POINTS = 420

    private var cancelled = false
    private let lock = NSLock()

    func cancel() {
        lock.lock(); cancelled = true; lock.unlock()
    }

    private var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }; return cancelled
    }

    // MARK: - 入口

    func analyze(path: String) throws -> [String: Any] {
        let pcm = try decodeToMono(path)
        let totalSec = Double(pcm.count) / AudioAnalyzer.SR
        if totalSec < 3.0 {
            throw AnalysisError(code: "TOO_SHORT",
                                message: String(format: "音频只有 %.1f 秒，至少要 3 秒", totalSec))
        }

        let frameCount = (pcm.count - AudioAnalyzer.FRAME) / AudioAnalyzer.HOP + 1
        if frameCount < 4 { throw AnalysisError(code: "TOO_SHORT", message: "有效帧太少") }

        var f0Series = [Double](repeating: 0, count: frameCount)
        var chroma = [Double](repeating: 0, count: 12)
        var avgSpec = [Double](repeating: 0, count: AudioAnalyzer.FRAME / 2)
        var flux = [Double](repeating: 0, count: frameCount)
        var prevMag: [Double]? = nil

        var harmonicSum = 0.0, harmonicCount = 0
        var centroidSum = 0.0, lowSum = 0.0, highSum = 0.0, totalSum = 0.0, flatSum = 0.0

        var freqs = [Double](repeating: 0, count: AudioAnalyzer.FRAME / 2)
        for k in 0..<(AudioAnalyzer.FRAME / 2) {
            freqs[k] = Double(k) * AudioAnalyzer.SR / Double(AudioAnalyzer.FRAME)
        }

        var frame = [Float](repeating: 0, count: AudioAnalyzer.FRAME)
        var re = [Double](repeating: 0, count: AudioAnalyzer.FRAME)
        var im = [Double](repeating: 0, count: AudioAnalyzer.FRAME)

        for f in 0..<frameCount {
            if isCancelled { throw AnalysisError(code: "CANCELLED", message: "分析已取消") }
            let off = f * AudioAnalyzer.HOP
            if off + AudioAnalyzer.FRAME > pcm.count { break }
            for i in 0..<AudioAnalyzer.FRAME { frame[i] = pcm[off + i] }

            // YIN 用原始帧（加窗会污染自相关）
            f0Series[f] = yinPitch(frame)

            // FFT 用汉宁窗帧
            for i in 0..<AudioAnalyzer.FRAME {
                let w = 0.5 - 0.5 * cos(2.0 * Double.pi * Double(i) / Double(AudioAnalyzer.FRAME - 1))
                re[i] = Double(frame[i]) * w
                im[i] = 0
            }
            fft(&re, &im)

            let half = AudioAnalyzer.FRAME / 2
            var mag = [Double](repeating: 0, count: half)
            for k in 0..<half {
                mag[k] = (re[k] * re[k] + im[k] * im[k]).squareRoot()
                avgSpec[k] += mag[k]
            }

            // 色谱
            for k in 1..<half {
                let fr = freqs[k]
                if fr < 60.0 || fr > 2000.0 { continue }
                chroma[pitchClassOf(fr)] += mag[k]
            }

            // 质心 / 低频高频能量 / 平坦度
            var msum = 0.0, mcent = 0.0, lowE = 0.0, highE = 0.0, logSum = 0.0
            for k in 1..<half {
                let m = mag[k]
                let fr = freqs[k]
                msum += m
                mcent += m * fr
                if fr < 500.0 { lowE += m }
                if fr >= 2000.0 && fr <= 8000.0 { highE += m }
                logSum += log(m + 1e-12)
            }
            if msum > 1e-9 {
                centroidSum += mcent / msum
                lowSum += lowE
                highSum += highE
                totalSum += msum
                let arith = msum / Double(half - 1)
                let geo = exp(logSum / Double(half - 1))
                flatSum += min(max(geo / (arith + 1e-12), 0), 1)
            }

            // 谐波性
            let f0 = f0Series[f]
            if f0 > 0 {
                var hSum = 0.0, allSum = 0.0
                for k in 1..<half { allSum += mag[k] }
                for h in 2...4 {
                    let bin = Int((f0 * Double(h) * Double(AudioAnalyzer.FRAME) / AudioAnalyzer.SR).rounded())
                    if bin > 0 && bin < half - 1 {
                        hSum += max(mag[bin - 1], max(mag[bin], mag[bin + 1]))
                    }
                }
                if allSum > 1e-9 {
                    harmonicSum += min(max(hSum / allSum, 0), 1)
                    harmonicCount += 1
                }
            }

            // 频谱通量
            if let pm = prevMag {
                var s = 0.0
                for k in 1..<half {
                    let d = mag[k] - pm[k]
                    if d > 0 { s += d }
                }
                flux[f] = s
            }
            prevMag = mag
        }

        let voicedCount = f0Series.filter { $0 > 0 }.count
        let voicedRatio = Double(voicedCount) / Double(max(frameCount, 1))

        let chromaSum = chroma.reduce(0, +)
        if chromaSum > 0 { for i in 0..<12 { chroma[i] /= chromaSum } }

        for k in 0..<(AudioAnalyzer.FRAME / 2) { avgSpec[k] /= Double(max(frameCount, 1)) }
        var specOut: [Double] = []
        let group = max(1, (AudioAnalyzer.FRAME / 2) / AudioAnalyzer.SPECTRUM_BINS)
        var idx = 0
        while idx < AudioAnalyzer.FRAME / 2 - group {
            var s = 0.0
            for j in 0..<group { s += avgSpec[idx + j] }
            specOut.append(s / Double(group))
            idx += group
        }

        let key = judgeKey(chroma)
        let tempo = estimateTempo(flux)
        let voicedF0 = f0Series.filter { $0 > 0 }
        let f0Mean = voicedF0.isEmpty ? 0 : voicedF0.reduce(0, +) / Double(voicedF0.count)
        var f0Std = 0.0
        if !voicedF0.isEmpty {
            let s = voicedF0.reduce(0) { $0 + ($1 - f0Mean) * ($1 - f0Mean) }
            f0Std = (s / Double(voicedF0.count)).squareRoot()
        }
        let vibrato = estimateVibratoRate(f0Series)
        let onsets = countOnsets(flux)
        let onsetPerSec = Double(onsets) / max(totalSec, 0.1)

        let features = Features(
            voicedRatio: voicedRatio,
            harmonicity: harmonicCount == 0 ? 0 : harmonicSum / Double(harmonicCount),
            centroid: frameCount == 0 ? 0 : centroidSum / Double(frameCount),
            lowRatio: totalSum < 1e-9 ? 0 : lowSum / totalSum,
            highRatio: totalSum < 1e-9 ? 0 : highSum / totalSum,
            flatness: frameCount == 0 ? 0 : flatSum / Double(frameCount),
            onsetPerSec: onsetPerSec,
            f0Mean: f0Mean,
            f0Std: f0Std,
            vibratoRate: vibrato,
            durationSec: totalSec
        )

        let curve = downsampleCurve(f0Series, frameCount)

        return [
            "duration_sec": totalSec,
            "f0": curve.0,
            "f0_time": curve.1,
            "chroma": chroma,
            "spectrum": specOut,
            "tempo": tempo,
            "tonic": key.tonic,
            "scale_type": key.scaleType,
            "men_guess": key.men,
            "men_confidence": key.confidence,
            "instruments": scoreInstruments(features)
        ]
    }

    // MARK: - 解码

    private func decodeToMono(_ path: String) throws -> [Float] {
        let url = URL(fileURLWithPath: path)
        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: url)
        } catch {
            throw AnalysisError(code: "DECODE_FAILED", message: "打不开音频文件：\(error.localizedDescription)")
        }

        let fmt = file.processingFormat
        let total = AVAudioFrameCount(file.length)
        guard total > 0 else { throw AnalysisError(code: "NO_AUDIO_STREAM", message: "这个文件里没有音频") }
        guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: total) else {
            throw AnalysisError(code: "DECODE_FAILED", message: "缓冲区分配失败，文件可能过大")
        }
        do {
            try file.read(into: buf)
        } catch {
            throw AnalysisError(code: "DECODE_FAILED", message: "读取失败：\(error.localizedDescription)")
        }

        let n = Int(buf.frameLength)
        let ch = Int(fmt.channelCount)
        guard n > 0, let data = buf.floatChannelData else {
            throw AnalysisError(code: "DECODE_FAILED", message: "解码后没有采样数据")
        }

        var mono = [Float](repeating: 0, count: n)
        for c in 0..<ch {
            let p = data[c]
            for i in 0..<n { mono[i] += p[i] }
        }
        for i in 0..<n { mono[i] /= Float(ch) }

        let srcRate = fmt.sampleRate
        if abs(srcRate - AudioAnalyzer.SR) < 0.5 { return mono }

        let ratio = srcRate / AudioAnalyzer.SR
        let outLen = Int(Double(n) / ratio)
        var out = [Float](repeating: 0, count: outLen)
        for i in 0..<outLen {
            let pos = Double(i) * ratio
            let i0 = min(Int(pos), n - 1)
            let i1 = min(i0 + 1, n - 1)
            let frac = Float(pos - Double(i0))
            out[i] = mono[i0] * (1 - frac) + mono[i1] * frac
        }
        return out
    }

    // MARK: - FFT（迭代基 2，与 Kotlin 版一致）

    private func fft(_ re: inout [Double], _ im: inout [Double]) {
        let n = re.count
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 {
                j ^= bit
                bit >>= 1
            }
            j |= bit
            if i < j {
                re.swapAt(i, j)
                im.swapAt(i, j)
            }
        }
        var len = 2
        while len <= n {
            let ang = -2.0 * Double.pi / Double(len)
            let wr = cos(ang), wi = sin(ang)
            var i = 0
            while i < n {
                var cr = 1.0, ci = 0.0
                for k in 0..<(len / 2) {
                    let a = i + k
                    let b = a + len / 2
                    let vr = re[b] * cr - im[b] * ci
                    let vi = re[b] * ci + im[b] * cr
                    let aur = re[a], aui = im[a]
                    re[b] = aur - vr
                    im[b] = aui - vi
                    re[a] = aur + vr
                    im[a] = aui + vi
                    let ncr = cr * wr - ci * wi
                    ci = cr * wi + ci * wr
                    cr = ncr
                }
                i += len
            }
            len <<= 1
        }
    }

    // MARK: - YIN

    private func yinPitch(_ frame: [Float]) -> Double {
        let n = frame.count
        let half = n / 2
        let tauMin = max(2, Int(AudioAnalyzer.SR / AudioAnalyzer.F0_MAX))
        let tauMax = min(half - 1, Int(AudioAnalyzer.SR / AudioAnalyzer.F0_MIN))

        var d = [Double](repeating: 0, count: tauMax + 1)
        for tau in 1...tauMax {
            var s = 0.0
            for i in 0..<half {
                let diff = Double(frame[i] - frame[i + tau])
                s += diff * diff
            }
            d[tau] = s
        }

        var cmnd = [Double](repeating: 0, count: tauMax + 1)
        cmnd[0] = 1.0
        var running = 0.0
        for tau in 1...tauMax {
            running += d[tau]
            cmnd[tau] = running <= 1e-12 ? 1.0 : d[tau] * Double(tau) / running
        }

        let threshold = 0.16
        var best = -1
        var tau = tauMin
        while tau <= tauMax {
            if cmnd[tau] < threshold {
                while tau + 1 <= tauMax && cmnd[tau + 1] < cmnd[tau] { tau += 1 }
                best = tau
                break
            }
            tau += 1
        }
        if best < 0 {
            var minV = 1.0, arg = -1
            for t in tauMin...tauMax where cmnd[t] < minV {
                minV = cmnd[t]; arg = t
            }
            if arg < 0 || minV > 0.45 { return 0 }
            best = arg
        }

        if best > 1 && best < tauMax {
            let y0 = cmnd[best - 1], y1 = cmnd[best], y2 = cmnd[best + 1]
            let denom = 2.0 * (2.0 * y1 - y2 - y0)
            if abs(denom) > 1e-12 {
                let shift = (y2 - y0) / denom
                if abs(shift) < 1.0 {
                    let hz = AudioAnalyzer.SR / (Double(best) + shift)
                    return (hz >= AudioAnalyzer.F0_MIN && hz <= AudioAnalyzer.F0_MAX) ? hz : 0
                }
            }
        }
        let hz = AudioAnalyzer.SR / Double(best)
        return (hz >= AudioAnalyzer.F0_MIN && hz <= AudioAnalyzer.F0_MAX) ? hz : 0
    }

    // MARK: - 调式 / 管门

    private let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    private let pentatonic = [0, 2, 4, 7, 9]
    private let heptatonic = [0, 2, 4, 5, 7, 9, 11]

    private func pitchClassOf(_ hz: Double) -> Int {
        let midi = 69.0 + 12.0 * log2(hz / 440.0)
        let pc = Int(midi.rounded()) % 12
        return (pc + 12) % 12
    }

    private struct KeyResult {
        let tonic: String
        let scaleType: String
        let men: String
        let confidence: Double
    }

    private func judgeKey(_ chroma: [Double]) -> KeyResult {
        if chroma.reduce(0, +) <= 1e-9 {
            return KeyResult(tonic: "?", scaleType: "未知", men: "待定", confidence: 0)
        }
        var bestScore = -1.0
        var bestTonic = 0
        var bestIsPent = true
        var bestCoverage = 0.0

        for tonic in 0..<12 {
            var pentIn = 0.0, pentOut = 0.0, heptIn = 0.0, heptOut = 0.0
            for pc in 0..<12 {
                let rel = ((pc - tonic) % 12 + 12) % 12
                if pentatonic.contains(rel) { pentIn += chroma[pc] } else { pentOut += chroma[pc] }
                if heptatonic.contains(rel) { heptIn += chroma[pc] } else { heptOut += chroma[pc] }
            }
            let pentScore = pentIn - pentOut * 1.6
            let heptScore = heptIn - heptOut * 1.0 - 0.05
            if pentScore > bestScore {
                bestScore = pentScore; bestTonic = tonic; bestIsPent = true; bestCoverage = pentIn
            }
            if heptScore > bestScore {
                bestScore = heptScore; bestTonic = tonic; bestIsPent = false; bestCoverage = heptIn
            }
        }

        let tonicName = noteNames[bestTonic]
        let conf = min(max(chroma[bestTonic] * 0.5 + bestCoverage * 0.5, 0), 1)
        var men = "待定"
        switch tonicName {
        case "D": men = "正空门"
        case "C": men = "倍思管"
        case "F": men = "五六四工"
        case "G": men = "毛一管"
        default: men = "待定"
        }
        return KeyResult(tonic: tonicName,
                         scaleType: bestIsPent ? "五声" : "七声",
                         men: men,
                         confidence: men == "待定" ? conf * 0.6 : conf)
    }

    // MARK: - 节拍 / 起音 / 颤音

    private func estimateTempo(_ flux: [Double]) -> Double {
        let frameCount = flux.count
        if frameCount < 16 { return 0 }
        let fps = AudioAnalyzer.SR / Double(AudioAnalyzer.HOP)
        let mean = flux.reduce(0, +) / Double(frameCount)
        let x = flux.map { $0 - mean }

        let minLag = Int((fps * 60.0 / 200.0).rounded())
        let maxLag = min(Int((fps * 60.0 / 60.0).rounded()), frameCount - 2)
        if maxLag <= minLag { return 0 }

        var bestLag = -1
        var bestVal = 0.0
        for lag in minLag...maxLag {
            var s = 0.0
            var i = 0
            while i + lag < frameCount {
                s += x[i] * x[i + lag]
                i += 1
            }
            s /= Double(frameCount - lag)
            if s > bestVal { bestVal = s; bestLag = lag }
        }
        if bestLag <= 0 || bestVal <= 1e-9 { return 0 }
        return 60.0 * fps / Double(bestLag)
    }

    private func countOnsets(_ flux: [Double]) -> Int {
        let frameCount = flux.count
        if frameCount < 3 { return 0 }
        let mean = flux.reduce(0, +) / Double(frameCount)
        let vari = flux.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(frameCount)
        let thr = mean + vari.squareRoot() * 1.2
        var c = 0
        for i in 1..<(frameCount - 1) {
            if flux[i] > thr && flux[i] >= flux[i - 1] && flux[i] > flux[i + 1] { c += 1 }
        }
        return c
    }

    private func estimateVibratoRate(_ f0: [Double]) -> Double {
        let fps = AudioAnalyzer.SR / Double(AudioAnalyzer.HOP)
        var cycles = 0.0, secs = 0.0
        var i = 0
        while i < f0.count {
            if f0[i] > 0 {
                var j = i
                while j < f0.count && f0[j] > 0 { j += 1 }
                let len = j - i
                if len >= 8 {
                    let m = f0[i..<j].reduce(0, +) / Double(len)
                    if m > 0 {
                        var crossings = 0, prev = 0
                        for k in i..<j {
                            let sign = f0[k] - m > 0 ? 1 : -1
                            if prev != 0 && sign != prev { crossings += 1 }
                            prev = sign
                        }
                        cycles += Double(crossings) / 2.0
                        secs += Double(len) / fps
                    }
                }
                i = j
            } else {
                i += 1
            }
        }
        if secs < 0.2 { return 0 }
        return min(max(cycles / secs, 0), 20)
    }

    // MARK: - 乐器打分

    private struct Features {
        let voicedRatio: Double
        let harmonicity: Double
        let centroid: Double
        let lowRatio: Double
        let highRatio: Double
        let flatness: Double
        let onsetPerSec: Double
        let f0Mean: Double
        let f0Std: Double
        let vibratoRate: Double
        let durationSec: Double
    }

    private func scoreInstruments(_ f: Features) -> [[String: Any]] {
        var list: [(String, Double, String)] = []

        var s1 = 0.0
        if f.voicedRatio > 0.55 { s1 += 0.25 }
        if f.harmonicity > 0.45 { s1 += 0.18 }
        if f.lowRatio > 0.42 { s1 += 0.18 }
        if f.onsetPerSec < 1.8 { s1 += 0.15 }
        if f.vibratoRate < 4.0 { s1 += 0.10 }
        if f.centroid < 1500 { s1 += 0.08 }
        list.append(("洞箫", min(max(s1, 0), 1),
                     "音高稳定（有声帧 \(Int(f.voicedRatio * 100))%）· 谐波强 · 低频为主 · 起音稀疏"))

        var s2 = 0.0
        if f.f0Mean > 280 { s2 += 0.22 }
        if f.harmonicity > 0.4 { s2 += 0.18 }
        if f.voicedRatio > 0.5 { s2 += 0.18 }
        if f.vibratoRate >= 2.5 && f.vibratoRate <= 8.0 { s2 += 0.18 }
        if f.onsetPerSec >= 1.0 && f.onsetPerSec <= 6.0 { s2 += 0.10 }
        list.append(("二弦", min(max(s2, 0), 1),
                     "基频居中偏高（均值 \(Int(f.f0Mean))Hz）· 有揉弦起伏"))

        var s3 = 0.0
        if f.onsetPerSec > 2.2 { s3 += 0.24 }
        if f.centroid > 1300 { s3 += 0.20 }
        if f.highRatio > 0.18 { s3 += 0.16 }
        if f.flatness > 0.04 { s3 += 0.12 }
        if f.f0Std > 40 { s3 += 0.10 }
        list.append(("琵琶", min(max(s3, 0), 1),
                     String(format: "起音密集（%.1f 次/秒）· 高频瞬态明显", f.onsetPerSec)))

        var s4 = 0.0
        if f.f0Mean >= 100 && f.f0Mean <= 300 { s4 += 0.25 }
        if f.lowRatio > 0.5 { s4 += 0.20 }
        if f.onsetPerSec >= 1.5 && f.onsetPerSec <= 5.0 { s4 += 0.15 }
        if f.harmonicity >= 0.2 && f.harmonicity <= 0.7 { s4 += 0.12 }
        if f.centroid < 1200 { s4 += 0.10 }
        list.append(("三弦", min(max(s4, 0), 1),
                     "低频厚实（均值 \(Int(f.f0Mean))Hz）· 中密起音"))

        var s5 = 0.0
        if f.voicedRatio < 0.35 { s5 += 0.28 }
        if f.flatness > 0.08 { s5 += 0.24 }
        if f.onsetPerSec < 2.5 { s5 += 0.15 }
        if f.harmonicity < 0.3 { s5 += 0.15 }
        if f.highRatio > 0.15 { s5 += 0.12 }
        list.append(("拍板", min(max(s5, 0), 1),
                     "音高不稳定（有声帧 \(Int(f.voicedRatio * 100))%）· 宽带瞬态 · 谐波弱"))

        var s6 = 0.0
        if f.vibratoRate >= 4.0 && f.vibratoRate <= 8.0 { s6 += 0.26 }
        if f.f0Mean >= 110 && f.f0Mean <= 450 { s6 += 0.20 }
        if f.harmonicity > 0.35 { s6 += 0.18 }
        if f.voicedRatio > 0.5 { s6 += 0.16 }
        if f.centroid >= 600 && f.centroid <= 2200 { s6 += 0.10 }
        list.append(("人声（唱）", min(max(s6, 0), 1),
                     String(format: "颤音 %.1fHz · 基频 %dHz · 乐句连贯", f.vibratoRate, Int(f.f0Mean))))

        let top = list.sorted { $0.1 > $1.1 }.prefix(4)
        return top.filter { $0.1 >= 0.3 }.map {
            ["name": $0.0, "score": $0.1, "evidence": $0.2]
        }
    }

    // MARK: - 曲线降采样

    private func downsampleCurve(_ f0: [Double], _ frameCount: Int) -> ([Double], [Double]) {
        let hop = max(1, frameCount / AudioAnalyzer.CURVE_POINTS)
        let fps = AudioAnalyzer.SR / Double(AudioAnalyzer.HOP)
        var vals: [Double] = []
        var times: [Double] = []
        var i = 0
        while i < frameCount {
            var bucket: [Double] = []
            for j in i..<min(i + hop, frameCount) where f0[j] > 0 {
                bucket.append(f0[j])
            }
            if bucket.isEmpty {
                vals.append(0)
            } else {
                let sorted = bucket.sorted()
                vals.append(sorted[sorted.count / 2])
            }
            times.append(Double(i) / fps)
            i += hop
        }
        return (vals, times)
    }
}
