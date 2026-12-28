import AVFoundation
import Darwin

// Two interpolated read heads, with a raised cosine crossfade.
final class PitchStream: @unchecked Sendable {
    private let mask = 65535
    private var ring = [Float](repeating:0,count:65536)
    private var write = 0, read = 0
    private var delay = 0.0, slope = 0.0
    private var oldDelay = 0.0, fade = 1.0
    // Match overlapping samples from past audio only, so analysis adds no lookahead.
    private func period() -> (Double,Double) {
        let stride = max(1,Int(rate/8000))
        let length = Int(rate*0.012)
        func score(_ lag:Int) -> Double {
            var xx = 0.0, yy = 0.0, xy = 0.0
            var k = read-1
            while k >= read-length {
                let x = Double(ring[k&mask]), y = Double(ring[(k-lag)&mask])
                xx += x*x
                yy += y*y
                xy += x*y
                k -= stride
            }
            return xy/sqrt(xx*yy+1e-20)
        }
        let low = Int(rate*0.0032), limit = Int(rate*0.011)
        var best = low, top = -2.0
        for lag in Swift.stride(from:low,through:limit,by:stride) {
            let value = score(lag)-0.06*Double(lag)/Double(limit)
            if value > top { top = value; best = lag }
        }
        var lag = best, confidence = -2.0
        for candidate in max(low,best-stride)...min(limit,best+stride) {
            let value = score(candidate)
            if value > confidence { confidence = value; lag = candidate }
        }
        return (Double(lag),confidence)
    }
    private var effect = 0
    private var phase = 0.0
    var style:Int {
        get { os_unfair_lock_lock(&lock); defer { os_unfair_lock_unlock(&lock) }; return effect }
        set { os_unfair_lock_lock(&lock); effect = newValue; os_unfair_lock_unlock(&lock) }
    }
    private var target = 0.0
    private var ready = false
    private var blockSize = 0
    private var stamp: UInt64 = 0
    private var expected: Double?
    private var lock = os_unfair_lock()
    let stats = Diagnostics()
    var rate = 48000.0
    var pitch: Float = 0 {
        didSet {
            let value = 1 - pow(2,Double(pitch)/1200)
            os_unfair_lock_lock(&lock)
            target = value
            os_unfair_lock_unlock(&lock)
        }
    }
    func push(_ src:UnsafePointer<Float>, _ n:Int, _ time:AudioTimeStamp) {
        guard os_unfair_lock_trylock(&lock) else { stats.miss(); return }
        defer { os_unfair_lock_unlock(&lock) }
        if time.mFlags.contains(.sampleTimeValid) {
            if let expected, abs(expected-time.mSampleTime)>0.5 { stats.miss() }
            expected = time.mSampleTime + Double(n)
        }
        var peak:Float = 0
        for i in 0..<n {
            ring[(write+i)&mask] = src[i]
            peak = max(peak,abs(src[i]))
        }
        blockSize = n
        stamp = time.mFlags.contains(.hostTimeValid) ? time.mHostTime : 0
        write += n
        stats.input(peak,n,rate)
    }
    private func sample(_ delay:Double)->Float {
        let d = Int(delay)
        let a = ring[(read-d)&mask]
        return a + Float(delay-Double(d))*(ring[(read-d-1)&mask]-a)
    }
    func render(_ dst:UnsafeMutablePointer<Float>, _ n:Int, _ time:AudioTimeStamp) {
        dst.update(repeating:0,count:n)
        guard os_unfair_lock_trylock(&lock) else { stats.miss(); return }
        defer { os_unfair_lock_unlock(&lock) }
        if !ready {
            guard write >= n else { return }
            read = write-n
            ready = true
            slope = target
            delay = rate*0.007
            fade = 1
        }
        if write-read < n { stats.miss(); ready = false; return }
        if write-read > n*3 { stats.miss(); read = write-n }
        let (periodFrames,confidence) = period()
        // Leave noisy consonants close to their original spectrum.
        let voiced = min(1,max(0,(confidence-0.16)/0.32))
        let desired = target < 0 && effect != 3 ? target*voiced : target
        let jump = confidence > 0.4 ? periodFrames : rate*0.010
        let margin = rate*0.003
        let base = write-read
        var sum = 0.0, high = 0.0
        for i in 0..<n {
            if effect >= 2 {
                phase += (effect == 2 ? 37 : 9.2)/rate
                phase -= floor(phase)
            }
            let trill = effect == 3 ? 0.078*sin(phase*2*Double.pi) : 0
            slope += (desired+trill-slope)*0.004
            if fade >= 1 && ((slope < 0 && delay <= margin) || (slope > 0 && delay >= rate*0.011)) {
                oldDelay = delay
                delay += slope < 0 ? jump : -jump
                fade = 0
            }
            let weight = fade < 1 ? 0.5+0.5*cos(fade*Double.pi) : 0
            let current = sample(delay)
            dst[i] = weight == 0 ? current : current + Float(weight)*(sample(oldDelay)-current)
            if effect == 2 {
                let roughness = 0.80 + 0.20*sin(phase*2*Double.pi)
                dst[i] = Float(0.42*tanh(4*Double(dst[i]))*roughness)
            } else if effect == 3 {
                dst[i] *= Float(0.83+0.17*cos(phase*2*Double.pi))
            }
            sum += delay + weight*(oldDelay-delay)
            high = max(high,weight > 0 ? max(delay,oldDelay) : delay)
            delay = max(0,min(rate*0.014,delay+slope))
            oldDelay = max(0,min(rate*0.014,oldDelay+slope))
            fade += 1/(rate*0.006)
            read += 1
        }
        if stamp > 0, time.mFlags.contains(.hostTimeValid) {
            let diff = (Double(time.mHostTime)-Double(stamp))*AVAudioTime.seconds(forHostTime:1000000000)/1e9
            let ms = (diff+Double(base-blockSize)/rate)*1000
            stats.played(ms+1000*sum/(rate*Double(n)),ms+1000*(high+1)/rate)
        }
    }
}
