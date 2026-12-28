import AVFoundation
import CoreAudio

struct Device: Identifiable {
    let id: AudioDeviceID
    let name: String
    static func outputs() -> [Device] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size)/4)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == 0 else { return [] }
        return ids.compactMap { id in
            var streams = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeOutput, mElement: 0)
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &size) == 0, size > 0 else { return nil }
            var label = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
            var name: Unmanaged<CFString>?
            size = UInt32(MemoryLayout.size(ofValue: name))
            guard AudioObjectGetPropertyData(id, &label, 0, nil, &size, &name) == 0, let name else { return nil }
            return Device(id: id, name: name.takeRetainedValue() as String)
        }
    }
}

struct Voice {
    let title: String
    let pitch, tone: Double
    static let presets = [Voice(title:"Feminine", pitch:3, tone:1.5), Voice(title:"Deep", pitch:-3, tone:-2),
                          Voice(title:"Vigilante",pitch:-5,tone:-1.5), Voice(title:"Songbird",pitch:6,tone:3)]
}

final class Processor {
    let engine = AVAudioEngine()
    let shift = PitchStream()
    var stats: Diagnostics { shift.stats }
    let eq = AVAudioUnitEQ(numberOfBands: 4)
    init() {
        for (i, band) in eq.bands.enumerated() {
            band.filterType = [.lowShelf, .highShelf, .parametric, .parametric][i]
            band.frequency = [300, 3600, 460, 2250][i]
            if i >= 2 { band.bandwidth = 1.3 }
            band.bypass = false
        }
    }
    func tune(_ pitch: Double, _ tone: Double, _ resonance: Double, style:Int = 0) {
        shift.style = style
        shift.pitch = Float(pitch * 100)
        eq.bands[0].gain = -Float(tone)
        eq.bands[1].gain = Float(tone)
        eq.bands[2].gain = -Float(resonance)*0.65
        eq.bands[3].gain = Float(resonance)
        eq.globalGain = -Float(abs(tone)+abs(resonance)*0.7)
    }
    func start(_ destination: AudioDeviceID) throws {
        var id = destination
        guard let unit = engine.outputNode.audioUnit,
              AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &id, 4) == noErr else { throw Failure.output }
        let mic = engine.inputNode
        let format = mic.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0,
              engine.outputNode.inputFormat(forBus: 0).sampleRate > 0 else { throw Failure.input }
        shift.rate = format.sampleRate
        let sink = AVAudioSinkNode { [shift] time, frames, buffers in
            if let data = buffers.pointee.mBuffers.mData {
                shift.push(data.assumingMemoryBound(to:Float.self),Int(frames),time.pointee)
            }
            return noErr
        }
        let mono = AVAudioFormat(standardFormatWithSampleRate:format.sampleRate,channels:1)!
        let source = AVAudioSourceNode(format:mono) { [shift] _, time, frames, buffers in
            if let data = buffers.pointee.mBuffers.mData {
                shift.render(data.assumingMemoryBound(to:Float.self),Int(frames),time.pointee)
            }
            return noErr
        }
        for node in [sink,source,eq] as [AVAudioNode] { engine.attach(node) }
        engine.connect(mic,to:sink,format:format)
        engine.connect(source,to:eq,format:mono)
        engine.connect(eq,to:engine.mainMixerNode,format:mono)
        try engine.start()
    }
    enum Failure: LocalizedError {
        case input, output
        var errorDescription: String? { "Check your Mac’s input and selected output, then refresh devices." }
    }
}

import Accelerate
import Darwin

final class Diagnostics: @unchecked Sendable {
    private let lock = NSLock()
    private var last: UInt64 = 0
    private var level: Float = 0
    private var rate = 0.0
    private(set) var frames = 0
    private var total = 0.0, high = 0.0
    private var count = 0, misses = 0
    func miss() {
        guard lock.try() else { return }
        misses += 1
        lock.unlock()
    }
    func input(_ peak:Float,_ n:Int,_ hz:Double) {
        guard lock.try() else { return }
        level = max(level,peak)
        frames = n
        rate = hz
        lock.unlock()
    }
    func played(_ ms:Double,_ maximum:Double) {
        guard lock.try() else { return }
        last = mach_absolute_time()
        total += ms
        count += 1
        high = max(high,maximum)
        lock.unlock()
    }
    func takeInterval() -> (Double,Double,Int,Int) {
        lock.lock()
        defer { lock.unlock() }
        let result = (total/Double(max(count,1)),high,misses,count)
        total = 0; high = 0; count = 0; misses = 0
        return result
    }
    func display() -> (String,String,Double) {
        lock.lock()
        let avg = total/Double(max(count,1)), top = high, gaps = misses
        let timestamp = last, peak = level, hz = rate, n = frames
        level = 0
        lock.unlock()
        let fresh = AVAudioTime.seconds(forHostTime: mach_absolute_time() &- timestamp) < 1
        let latency = !fresh || timestamp == 0 ? "Local delay   —" :
            String(format:"Est. avg %.1f ms   High %.1f ms   Gaps %d",avg,top,gaps)
        let db = 20 * log10(max(Double(peak),0.00001))
        return (latency,String(format:"%.1f kHz   ·   %d frames   ·   Mic peak %.0f dBFS",hz/1000,n,db),db)
    }
}
