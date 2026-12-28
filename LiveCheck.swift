import AppKit
import AVFoundation
import Accelerate

final class Meter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var peak: Float = 0
    func add(_ buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        var level: Float = 0
        vDSP_rmsqv(data[0], 1, &level, vDSP_Length(buffer.frameLength))
        lock.lock()
        count += 1
        peak = max(peak,level)
        lock.unlock()
    }
    func read() -> (Int,Float) {
        lock.lock()
        defer { count = 0; peak = 0; lock.unlock() }
        return (count,peak)
    }
}
extension Studio {
    func liveCheck() {
        guard let index = devices.firstIndex(where: { $0.name.contains("MacBook Air Speakers") }) else { print("No built-in output");exit(2) }
        output.selectItem(at:index+1)
        update()
        toggle()
    }
    func checkSignal(_ p: Processor, _ meter: Meter, _ step:Int = 0) {
        DispatchQueue.main.asyncAfter(deadline:.now()+1.5) { [self] in
            let (blocks, rms) = meter.read()
            let (mean, high, gaps, count) = p.stats.takeInterval()
            print(mean, high, gaps, count, Voice.presets[voice.selectedSegment].title, blocks, rms, p.shift.pitch, delay.stringValue, details.stringValue)
            fflush(stdout)
            guard count > 0, mean > 0, high < 50, gaps == 0, active === p, p.engine.isRunning, blocks > 0, rms > 0, p.engine.mainMixerNode.outputVolume == 0 else { exit(3) }
            if step == 7 { stop(); print("PASS"); exit(0) }
            voice.selectedSegment = 1 - voice.selectedSegment
            preset()
            checkSignal(p,meter,step+1)
        }
    }
}
