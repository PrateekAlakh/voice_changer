import AppKit
import AVFoundation

@main @MainActor
final class Studio: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = Studio()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
    let scope = Scope(), replayMeter = Meter()
    let recordTesting = CommandLine.arguments.contains("--record-check")
    let checking = CommandLine.arguments.contains("--live-check")
    let window = NSWindow(contentRect: NSRect(x:0,y:0,width:1020,height:734), styleMask:[.titled,.closable,.miniaturizable,.resizable], backing:.buffered, defer:false)
    let values = (0..<3).map { _ in NSTextField(labelWithString:"") }
    let output = NSPopUpButton()
    let pitch = NSSlider(), tone = NSSlider(), resonance = NSSlider()
    let status = NSTextField(labelWithString:"Choose an output to start")
    let root = Canvas(), library = Canvas(), scroll = NSScrollView()
    var positions = [(CGFloat,CGFloat)->Void]()
    let nav = [Tile(),Tile()], search = NSSearchField()
    let heading = NSTextField(labelWithString:""), empty = NSTextField(labelWithString:"No matching voices")
    var cards = [Tile](), liveViews = [NSView](), recordViews = [NSView]()
    var recordingPage = false, pending = false
    var takes = [Take](), capture:Take?, playback:AVAudioEngine?
    let compare = NSSegmentedControl(labels:["Original","Modified"],trackingMode:.selectOne,target:nil,action:nil)
    let seek = NSSlider(), transport = Tile(), repeatButton = Tile(), clear = NSButton()
    let signalTitle = NSTextField(labelWithString:"Processed signal"), saveSetting = NSButton()
    var slot = 0, audition:Audition?, playTimer:Timer?
    let plays = [Tile(),Tile()]
    let start = Tile(), mute = Tile(), refresh = NSButton()
    let voice = NSSegmentedControl(labels:Voice.presets.map(\.title), trackingMode:.selectOne,target:nil,action:nil)
    var devices = [Device]()
    var active: Processor?
    var observer: NSObjectProtocol?

    let delay = NSTextField(labelWithString:"Local delay   —")
    let details = NSTextField(labelWithString:"Start voice to see live measurements")
    let bar = NSProgressIndicator()
    var timer: Timer?
    @objc func refreshStats() {
        guard let active else { return }
        if let take = capture {
            status.stringValue = String(format:"Recording   %.1f / 15 s",take.seconds)
            if take.seconds >= 15 { stop() }; return
        }
        let (text, info, db) = active.stats.display()
        delay.stringValue = text
        details.stringValue = info
        bar.doubleValue = db
    }
    func applicationDidFinishLaunching(_ notification:Notification) {
        let menu = NSMenu()
        let item = menu.addItem(withTitle:"AlterEgo",action:nil,keyEquivalent:"")
        item.submenu = NSMenu()
        item.submenu?.addItem(withTitle:"About AlterEgo",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        item.submenu?.addItem(.separator())
        item.submenu?.addItem(withTitle:"Quit AlterEgo",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu = menu
        window.title = "AlterEgo"
        window.isReleasedWhenClosed = false
        layoutStudio()
        window.center()
        if CommandLine.arguments.contains("--test-controls") {
            let view = window.contentView!
            view.layoutSubtreeIfNeeded()
            let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:bitmap)
            try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"studio-preview.png"))
            for x in stride(from:0,to:1020,by:5) {
                for y in stride(from:0,to:734,by:5) {
                    _ = window.contentView!.hitTest(NSPoint(x:x,y:y))
                }
            }
            navigate(nav[1])
            let format = AVAudioFormat(standardFormatWithSampleRate:48000,channels:1)!
            let input = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:48000)!
            input.frameLength = 48000
            for j in 0..<48000 { input.floatChannelData![0][j] = 0.02 * sin(Float(j)*0.03) }
            for i in 0...2 {
                let test = Take("Test \(i)",format)
                for _ in 0...15 { test.append(input) }
                precondition(test.seconds == 15 && test.audio.floatChannelData![0][500] == input.floatChannelData![0][500])
                capture = test
                stop()
            }
            precondition(takes.count == 2 && takes[0].name == "Test 1" && plays[1].isEnabled)
            seek.doubleValue = 4
            scrub()
            selectVoice(cards[2])
            precondition(seek.doubleValue == 4)
            let second = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
            view.cacheDisplay(in:view.bounds,to:second)
            try! second.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"record-preview.png"))
            precondition(recordingPage && output.isHidden && !plays[0].isHidden)
            clearTakes()
            precondition(takes.isEmpty && !plays[0].isEnabled)
            search.stringValue = "Deep"
            filterCards()
            precondition(cards[0].isHidden && !cards[1].isHidden)
            selectVoice(cards[1])
            navigate(nav[0])
            voice.selectedSegment = 1
            preset()
            precondition(cards[1].selected)
            reloadDevices()
            print("Control test passed")
            exit(0)
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        if recordTesting { recordCheck() } else if checking { liveCheck() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
    @objc func preset() {
        for b in cards { b.selected = b.tag == voice.selectedSegment }
        if playback == nil { scope.purple = voice.selectedSegment == 0; scope.needsDisplay = true }
        let v = Voice.presets[voice.selectedSegment]
        pitch.doubleValue = v.pitch
        tone.doubleValue = v.tone
        resonance.doubleValue = voice.selectedSegment == 0 ? 2.5 : 0
        if let saved = UserDefaults.standard.array(forKey:tuningKey) as? [Double],saved.count == 3 {
            pitch.doubleValue = saved[0]
            tone.doubleValue = saved[1]
            resonance.doubleValue = saved[2]
        }
        tune()
    }
    var tuningKey:String { "settings." + Voice.presets[voice.selectedSegment].title }
    @objc func resetTuning() {
        UserDefaults.standard.removeObject(forKey:tuningKey)
        preset()
    }
    @objc func saveTuning() {
        UserDefaults.standard.set([pitch.doubleValue,tone.doubleValue,resonance.doubleValue],forKey:tuningKey)
        saveSetting.title = "Saved"
    }
    @objc func tune() {
        for (i,s) in [pitch,tone,resonance].enumerated() {
            values[i].stringValue = String(format:"%+.1f %@",s.doubleValue,i == 0 ? "st" : "dB")
        }
        saveSetting.title = "Save"
        let processor = recordingPage ? audition?.processor : active
        processor?.tune(pitch.doubleValue,tone.doubleValue,resonance.doubleValue,style:voice.selectedSegment)
        if recordingPage { updateRecorder() }
    }
    @objc func reloadDevices() {
        devices = Device.outputs()
        output.removeAllItems()
        output.addItem(withTitle:"Choose output")
        for d in devices { output.menu?.addItem(withTitle:d.name,action:nil,keyEquivalent:"") }
        update()
    }
    @objc func update() {
        start.isEnabled = !pending && (recordingPage ? !devices.isEmpty : output.indexOfSelectedItem > 0)
        updateRecorder()
        for n in nav {
            n.isEnabled = !pending && active == nil
            n.toolTip = active == nil ? nil : "Stop audio before changing pages"
        }
        start.setAccessibilityLabel(start.title)
        for v in cards { v.isEnabled = !recordingPage || (active == nil && !pending) }
        if active == nil && ["Idle","Ready","Choose an output to start"].contains(status.stringValue) { status.stringValue = start.isEnabled ? "Ready" : "Choose an output to start" }
        start.title = active == nil ? (recordingPage ? "Record take" : "Start voice") : "Stop"
        mute.isEnabled = active != nil && !checking
        refresh.isEnabled = active == nil
        output.isEnabled = active == nil
    }
    @objc func toggleMute() {
        guard let mixer = active?.engine.mainMixerNode else { return }
        let silence = mixer.outputVolume > 0
        mixer.outputVolume = silence ? 0 : 1
        mute.title = silence ? "Unmute" : "Mute"
        status.stringValue = silence ? "Muted" : "Live"
    }
    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        timer?.invalidate()
        timer = nil
        delay.stringValue = "Local delay   —"
        details.stringValue = recordingPage ? "New takes replace the oldest after two" : "Start voice to see live measurements"
        bar.doubleValue = -70
        scope.reset()
        active?.engine.stop()
        if capture != nil { active?.engine.inputNode.removeTap(onBus:0) }
        else { active?.eq.removeTap(onBus:0) }
        if let take = capture {
            if take.seconds > 0 {
                takes = Array((takes + [take]).suffix(2))
                slot = takes.count-1
                seek.doubleValue = 0
                compare.selectedSegment = 1
                waveform()
            }
            capture = nil
        }
        active = nil
        if recordingPage { waveform() }
        mute.title = "Mute"
        status.stringValue = recordingPage ? "Ready to record" : "Idle"
        update()
    }
    @objc func toggle() {
        if active != nil { stop(); return }
        guard !pending, !devices.isEmpty else { return }
        endPlayback()
        let device = recordingPage ? devices.first(where: { $0.name.contains("MacBook") }) ?? devices[0] : devices[output.indexOfSelectedItem-1]
        pending = true
        update()
        start.isEnabled = false
        output.isEnabled = false
        refresh.isEnabled = false
        AVCaptureDevice.requestAccess(for:.audio) { [weak self] granted in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window.isVisible else { return }
                defer { self.pending = false; self.update() }
                guard granted else {
                    if self.checking || self.recordTesting { print("Mic denied"); exit(4) }
                    self.status.stringValue = "Allow microphone access in System Settings → Privacy & Security."
                    return
                }
                let p = Processor()
                p.tune(self.pitch.doubleValue,self.tone.doubleValue,self.resonance.doubleValue,style:self.voice.selectedSegment)
                do {
                    let meter = Meter()
                    let envelope = Envelope()
                    if self.recordingPage {
                        let mic = p.engine.inputNode
                        let format = mic.outputFormat(forBus:0)
                        guard format.sampleRate > 0, format.channelCount > 0,
                              let mono = AVAudioFormat(standardFormatWithSampleRate:format.sampleRate,channels:1) else { throw Processor.Failure.input }
                        let original = Take("Original",mono)
                        mic.installTap(onBus:0,bufferSize:1024,format:format) { buffer,_ in
                            original.append(buffer)
                            envelope.add(buffer)
                        }
                        p.engine.mainMixerNode.outputVolume = 0
                        try p.engine.start()
                        self.capture = original
                        self.delay.stringValue = "Recording original"
                        self.signalTitle.stringValue = "Microphone input"
                        self.seek.doubleValue = 0
                    } else {
                        let verify = self.checking
                        if verify { p.engine.mainMixerNode.outputVolume = 0 }
                        try p.start(device.id)
                        p.eq.installTap(onBus:0,bufferSize:1024,format:nil) { buffer,_ in
                            envelope.add(buffer)
                            if verify { meter.add(buffer) }
                        }
                    }
                    self.scope.start(envelope,self.voice.selectedSegment == 0)
                    if self.checking { self.checkSignal(p,meter) }
                    self.active = p
                    if self.recordTesting { self.measureTake(self.voice.selectedSegment) }
                    self.timer = Timer.scheduledTimer(timeInterval:0.2,target:self,selector:#selector(self.refreshStats),userInfo:nil,repeats:true)
                    self.status.stringValue = "Live"
                    self.observer = NotificationCenter.default.addObserver(forName:.AVAudioEngineConfigurationChange,object:p.engine,queue:.main) { [weak self, weak p] _ in
                        DispatchQueue.main.async {
                            guard let self, let p, self.active === p else { return }
                            self.stop()
                            self.status.stringValue = "Audio changed. Refresh devices before restarting."
                        }
                    }
                } catch { if self.checking || self.recordTesting { print(error); exit(5) }; self.status.stringValue = error.localizedDescription }
            }
        }
    }
}
