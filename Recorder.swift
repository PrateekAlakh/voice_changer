import AppKit
import AVFoundation

final class Take: @unchecked Sendable {
    let name:String
    private let lock = NSLock()
    let audio:AVAudioPCMBuffer
    init(_ name:String,_ format:AVAudioFormat) {
        self.name = name
        audio = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(format.sampleRate*15))!
    }
    func append(_ b:AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        let n = min(b.frameLength,audio.frameCapacity-audio.frameLength)
        if n > 0, let src = b.floatChannelData, let dst = audio.floatChannelData {
            dst[0].advanced(by:Int(audio.frameLength)).update(from:src[0],count:Int(n))
            audio.frameLength += n
        }
    }
    var seconds:Double {
        lock.lock()
        defer { lock.unlock() }
        return Double(audio.frameLength)/audio.format.sampleRate
    }
}

// One read position for dry and processed playback. The render thread never
// writes to the microphone take, even when the user changes presets.
final class Audition: @unchecked Sendable {
    let clip:AVAudioPCMBuffer
    let processor = Processor()
    private let lock = NSLock()
    private var frame = 0
    private var dry = false, looping = false
    private var tail = 0
    init(_ take:Take) {
        clip = take.audio
        processor.shift.rate = clip.format.sampleRate
    }
    func set(_ offset:Double, original:Bool, loop:Bool) {
        lock.lock()
        if offset >= 0 {
            frame = min(Int(clip.frameLength),Int(offset*clip.format.sampleRate))
            tail = 0
        }
        dry = original
        looping = loop
        lock.unlock()
        processor.eq.bypass = original
    }
    func position() -> (Double,Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (Double(frame)/clip.format.sampleRate,tail > Int(clip.format.sampleRate*0.12))
    }
    func fill(_ dst:UnsafeMutablePointer<Float>,_ n:Int) {
        dst.update(repeating:0,count:n)
        guard lock.try() else { return }
        defer { lock.unlock() }
        let length = Int(clip.frameLength)
        guard length > 0, let samples = clip.floatChannelData?[0] else { return }
        var i = 0
        while i < n {
            if frame == length {
                if looping { frame = 0 }
                else { tail += n-i; break }
            }
            let count = min(n-i,length-frame)
            dst.advanced(by:i).update(from:samples+frame,count:count)
            i += count
            frame += count
        }
        if !dry {
            processor.shift.push(dst,n,AudioTimeStamp())
            processor.shift.render(dst,n,AudioTimeStamp())
        }
    }
}

extension Studio {
    func buildRecorder() {
        let before = root.subviews.count
        box(667,278,322,228,0.56,0,0.44,0.65)
        label("Compare voices",687,295,17,.white,0.56)
        action(clear,"Clear",#selector(clearTakes))
        clear.contentTintColor = mint
        put(clear,914,291,57,27,1)
        for (i,b) in plays.enumerated() {
            action(b,"Empty",#selector(chooseTake(_:)))
            b.tag = i
            put(b,687+CGFloat(i)*144,330,135,33,0.56+Double(i)*0.22,0,0.22)
        }
        compare.target = self
        compare.action = #selector(changeMode)
        compare.selectedSegment = 1
        compare.controlSize = .large
        put(compare,684,373,286,36,0.56,0,0.44)
        action(transport,"Play",#selector(play))
        put(transport,687,419,135,36,0.56,0,0.22)
        action(repeatButton,"Loop",#selector(repeatTake))
        put(repeatButton,831,419,135,36,0.78,0,0.22)
        label("System output  ·  In memory only",687,465,12,secondary,0.56)
        recordViews = Array(root.subviews.dropFirst(before))
    }
    var chosen:Take? { takes.indices.contains(slot) ? takes[slot] : nil }
    func updateRecorder() {
        let ready = !pending && active == nil
        for (i,b) in plays.enumerated() {
            b.isEnabled = ready && takes.indices.contains(i)
            b.selected = i == slot && b.isEnabled
            b.title = takes.indices.contains(i) ? String(format:"%d  ·  %.1f s",i+1,takes[i].seconds) : "Take \(i+1)"
        }
        for button in [transport,repeatButton] { button.isEnabled = ready && chosen != nil }
        clear.isEnabled = ready && chosen != nil
        seek.isEnabled = ready && chosen != nil
        compare.isEnabled = ready && chosen != nil
        if recordingPage && ready {
            delay.stringValue = chosen == nil ? "Record once, try every voice" : "Take \(slot+1)   ·   " + (compare.selectedSegment == 0 ? "Original" : Voice.presets[voice.selectedSegment].title)
            details.stringValue = "15 s per take  ·  Third take replaces the oldest"
            showPosition()
        }
    }
    func showPosition() {
        guard recordingPage else { return }
        seek.maxValue = chosen?.seconds ?? 1
        signalTitle.stringValue = String(format:"Original waveform     %.1f / %.1f s",seek.doubleValue,chosen?.seconds ?? 0)
        scope.progress = chosen == nil ? nil : seek.doubleValue/max(0.001,seek.maxValue)
        scope.needsDisplay = true
    }
    func waveform() {
        scope.reset()
        if let clip = chosen?.audio, let src = clip.floatChannelData?[0] {
            let length = Int(clip.frameLength)
            for i in 0..<150 {
                var peak:Float = 0
                for j in (i*length/150)..<((i+1)*length/150) { peak = max(peak,abs(src[j])) }
                scope.history[i] = CGFloat(max(0,min(1,(20*log10(max(peak,0.00001))+68)/60)))
            }
        }
        showPosition()
    }
    @objc func chooseTake(_ b:Tile) {
        endPlayback()
        slot = b.tag
        seek.doubleValue = 0
        waveform()
        update()
    }
    @objc func clearTakes() {
        endPlayback()
        takes.removeAll()
        slot = 0
        seek.doubleValue = 0
        waveform()
        update()
    }
    @objc func changeMode() {
        audition?.set(-1,original:compare.selectedSegment == 0,loop:repeatButton.selected)
        updateRecorder()
    }
    @objc func repeatTake() {
        repeatButton.selected.toggle()
        repeatButton.title = repeatButton.selected ? "Loop on" : "Loop"
        changeMode()
    }
    @objc func scrub() {
        audition?.set(seek.doubleValue,original:compare.selectedSegment == 0,loop:repeatButton.selected)
        showPosition()
    }
    func endPlayback() {
        playTimer?.invalidate()
        playTimer = nil
        playback?.stop()
        playback = nil
        audition = nil
        transport.title = "Play"
        if recordingPage { status.stringValue = "Ready" }
        update()
    }
    @objc func tickPlayback() {
        guard let (time,done) = audition?.position() else { return }
        seek.doubleValue = time
        if done { seek.doubleValue = 0; endPlayback() }
        showPosition()
    }
    @objc func play() {
        if playback != nil { endPlayback(); return }
        guard let take = chosen, active == nil else { return }
        if seek.doubleValue >= take.seconds { seek.doubleValue = 0 }
        let a = Audition(take)
        let p = a.processor
        let engine = p.engine
        let source = AVAudioSourceNode(format:a.clip.format) { [weak a] _,_,n,buffers in
            if let out = buffers.pointee.mBuffers.mData {
                a?.fill(out.assumingMemoryBound(to:Float.self),Int(n))
            }
            return noErr
        }
        engine.attach(source)
        engine.attach(p.eq)
        engine.connect(source,to:p.eq,format:a.clip.format)
        engine.connect(p.eq,to:engine.mainMixerNode,format:a.clip.format)
        audition = a
        tune()
        scrub()
        if recordTesting {
            engine.mainMixerNode.outputVolume = 0
            p.eq.installTap(onBus:0,bufferSize:1024,format:nil) { [replayMeter] b,_ in replayMeter.add(b) }
        }
        do {
            try engine.start()
            playback = engine
            status.stringValue = "Playing through system output"
            transport.title = "Pause"
            playTimer = Timer.scheduledTimer(timeInterval:0.04,target:self,selector:#selector(tickPlayback),userInfo:nil,repeats:true)
        } catch { endPlayback(); status.stringValue = error.localizedDescription }
    }
}
