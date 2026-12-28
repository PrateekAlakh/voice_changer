import AppKit
import AVFoundation
import Accelerate

// The visualization keeps envelope peaks only. No PCM leaves the tap.
final class Envelope: @unchecked Sendable {
    private let lock = NSLock()
    private var levels = [Float](repeating:0,count:32)
    private var head = 0, tail = 0
    func add(_ b:AVAudioPCMBuffer) {
        guard let src = b.floatChannelData?[0], lock.try() else { return }
        defer { lock.unlock() }
        let step = max(1,Int(b.format.sampleRate/30))
        for i in stride(from:0,to:Int(b.frameLength),by:step) {
            var p:Float = 0
            vDSP_maxmgv(src+i,1,&p,vDSP_Length(min(step,Int(b.frameLength)-i)))
            levels[head%32] = p
            head += 1
            tail = max(head-8,tail)
        }
    }
    func next() -> Float? {
        lock.lock()
        defer { lock.unlock() }
        guard tail < head else { return nil }
        defer { tail += 1 }
        return levels[tail%32]
    }
}
final class Scope:NSView {
    var purple = true
    var history = [CGFloat](repeating:0,count:150)
    private var timer:Timer?
    var progress:Double?
    var peak:Float = 0
    func start(_ input:Envelope, _ feminine:Bool) {
        reset()
        purple = feminine
        timer = Timer.scheduledTimer(timeInterval:1.0/30,target:self,selector:#selector(tick(_:)),userInfo:input,repeats:true)
    }
    @objc func tick(_ clock:Timer) {
        guard let value = (clock.userInfo as? Envelope)?.next() else { return }
        peak = max(value,peak)
        history.removeFirst()
        history.append(CGFloat(min(1,max(0,(20*log10(max(value,0.00001))+68)/60))))
        needsDisplay = true
    }
    func reset() {
        progress = nil
        timer?.invalidate()
        timer = nil
        history = Array(repeating:0,count:150)
        peak = 0
        needsDisplay = true
    }
    override func draw(_ rect:NSRect) {
        let accent = purple ? NSColor(hex:0xc29aff) : mint
        let step = bounds.width/150
        for (i,value) in history.enumerated() {
            let h = max(2,value*bounds.height)
            let bar = NSRect(x:Double(i)*step,y:(bounds.height-h)/2,width:step*0.62,height:h)
            let color = accent.blended(withFraction:Double(i)/150,of:purple ? mint : .systemBlue) ?? accent
            color.withAlphaComponent(value == 0 ? 0.3 : Double(i)/150 < (progress ?? 1) ? 1 : 0.42).setFill()
            NSBezierPath(roundedRect:bar,xRadius:1.2,yRadius:1.2).fill()
        }
    }
}

extension Studio {
    func recordCheck() {
        navigate(nav[1])
        toggle()
    }
    func measureTake(_ index:Int) {
        DispatchQueue.main.asyncAfter(deadline:.now()+2.4) { [self] in
            guard let take = capture, take.seconds > 1, scope.peak > 0 else { exit(6) }
            print("Captured",take.seconds)
            stop()
            verifyClip(-1)
        }
    }
    func verifyClip(_ index:Int) {
        if index >= 0 { selectVoice(cards[index]) }
        else { compare.selectedSegment = 0; changeMode() }
        seek.doubleValue = 0.25
        play()
        observeReplay(index,0)
    }
    func observeReplay(_ index:Int,_ count:Int) {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.15) { [self] in
            if playback != nil && count < 50 { observeReplay(index,count+1); return }
            let (blocks,level) = replayMeter.read()
            print(index,blocks,level)
            fflush(stdout)
            guard playback == nil, blocks > 0, level > 0 else { exit(8) }
            if index+1 < cards.count { verifyClip(index+1) }
            else { clearTakes(); print("PASS"); exit(0) }
        }
    }
}
