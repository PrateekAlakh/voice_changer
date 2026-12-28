import AppKit

extension NSColor {
    convenience init(hex:Int) {
        self.init(srgbRed:CGFloat(hex>>16)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1)
    }
}
let mint = NSColor(hex:0x67e6c5)
let secondary = NSColor(hex:0xa3aec3)
let surface = NSColor(hex:0x1b2130)
final class Canvas:NSView { override var isFlipped:Bool { true } }

final class Tile:NSButton {
    var selected = false { didSet { needsDisplay = true } }
    var icon = ""
    var card = false
    var primary = false
    override var isFlipped:Bool { true }
    private var hover = false
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner as? Tile === self { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.activeInKeyWindow,.inVisibleRect],owner:self))
    }
    override func mouseEntered(with event:NSEvent) { hover = true; needsDisplay = true }
    override func mouseExited(with event:NSEvent) { hover = false; needsDisplay = true }
    override func resetCursorRects() { if isEnabled { addCursorRect(bounds,cursor:.pointingHand) } }
    override func draw(_ dirtyRect:NSRect) {
        let accent = card ? NSColor(hex:[0xd4a6ff,0x67e6c5,0xffbf70,0x9bdbff][tag]) : mint
        let path = NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:card ? 16:10,yRadius:card ? 16:10)
        let color = primary && isEnabled ? mint : selected ? accent.withAlphaComponent(0.14) : NSColor(hex:0x272e40)
        ((isHighlighted || hover) && isEnabled ? color.highlight(withLevel:0.12) ?? color : color).setFill()
        path.fill()
        if card {
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            let base = NSColor(hex:[0x412d58,0x133f44,0x452d22,0x193255][tag])
            NSGradient(starting:base,ending:NSColor(hex:0x1c2032))!.draw(in:bounds,angle:10)
            let center = bounds.width*0.73
            let edge = NSColor(hex:[0xf89edc,0x52a1ff,0xe46036,0x946cff][tag])
            for j in 0...82 {
                let f = Double(j)/82
                let p = NSBezierPath()
                for i in 0...100 {
                    let t = Double(i)*Double.pi/50
                    let radius = 39+19*f+12*sin(t*3+f*4)
                    let x = tag == 0 ? radius*cos(t)+35*(f-0.5) : 92*cos(t)*(0.65+0.35*f)
                    let y = tag == 0 ? radius*sin(t)*0.85+18*cos(t+f*5) : 23*sin(t)+22*cos(2*t+f*4)+53*(f-0.5)
                    let point = NSPoint(x:center+x*0.66,y:105+y*0.55-x*0.19+sin(t*Double(tag+1))*Double(tag)*3)
                    if i == 0 { p.move(to:point) } else { p.line(to:point) }
                }
                let line = accent.blended(withFraction:f,of:edge) ?? accent
                line.withAlphaComponent(0.22+0.45*pow(cos(f*7),2)).setStroke()
                p.lineWidth = 0.8
                p.stroke()
            }
            NSGraphicsContext.restoreGraphicsState()
            if selected || hover { accent.withAlphaComponent(selected ? 1:0.55).setStroke(); path.lineWidth = selected ? 2:1; path.stroke() }
        }
        let fg:NSColor = !isEnabled ? secondary : primary ? NSColor(hex:0x102128) : selected ? accent : .white
        let font = NSFont.systemFont(ofSize:card ? 13:14,weight:.semibold)
        let attrs:[NSAttributedString.Key:Any] = [.font:font,.foregroundColor:fg]
        let size = title.size(withAttributes:attrs)
        let x = card ? 20 : !icon.isEmpty ? 44 : (bounds.width-size.width)/2
        title.draw(at:NSPoint(x:x,y:card ? 13:(bounds.height-size.height)/2),withAttributes:attrs)
        if card {
            let text = ["Light & bright","Low & warm","Dark & gritty","High & trilling"][tag]
            text.draw(at:NSPoint(x:20,y:40),withAttributes:[.font:NSFont.systemFont(ofSize:13),.foregroundColor:NSColor.white.withAlphaComponent(0.8)])
        }
        if card {
            let badge = selected ? "●" : "○"
            badge.draw(at:NSPoint(x:21,y:91),withAttributes:[.font:NSFont.systemFont(ofSize:16,weight:.bold),.foregroundColor:accent])
        }
        let symbol = card ? "" : icon
        if !symbol.isEmpty, let img = NSImage(systemSymbolName:symbol,accessibilityDescription:nil)?.withSymbolConfiguration(.init(paletteColors:[fg])) {
            img.draw(in:NSRect(x:card ? bounds.width-40 : 13,y:card ? 18:(bounds.height-20)/2,width:20,height:20),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        }
    }
}

extension Studio:NSWindowDelegate,NSSearchFieldDelegate {
    func windowDidResize(_ notification:Notification) { arrange() }
    func arrange() {
        for block in positions { block(root.bounds.width,root.bounds.height) }
        filterCards()
    }
    func put(_ v:NSView,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ dx:CGFloat=0,_ dy:CGFloat=0,_ dw:CGFloat=0,_ dh:CGFloat=0) {
        root.addSubview(v)
        positions.append { width,height in
            let a = width-1020, b = height-734
            v.frame = NSRect(x:x+a*dx,y:y+b*dy,width:w+a*dw,height:h+b*dh)
        }
    }
    func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ dx:CGFloat=0,_ dy:CGFloat=0,_ dw:CGFloat=0,_ dh:CGFloat=0,_ color:NSColor=surface) {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = color.cgColor
        v.layer?.cornerRadius = x == 0 ? 0 : 16
        put(v,x,y,w,h,dx,dy,dw,dh)
    }
    func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor = .white,_ dx:CGFloat=0,_ dy:CGFloat=0) {
        let f = NSTextField(labelWithString:text)
        f.font = .systemFont(ofSize:size,weight:size >= 15 ? .semibold:.medium)
        f.textColor = color
        f.sizeToFit()
        put(f,x,y,f.frame.width+5,f.frame.height+2,dx,dy)
    }
    func action(_ b:NSButton,_ text:String,_ selector:Selector) {
        b.title = text
        b.target = self
        b.action = selector
        b.isBordered = false
        b.setAccessibilityLabel(text)
    }
    func layoutStudio() {
        window.appearance = NSAppearance(named:.darkAqua)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentMinSize = NSSize(width:960,height:688)
        window.backgroundColor = NSColor(hex:0x101420)
        window.contentView = root
        root.wantsLayer = true
        root.layer?.backgroundColor = window.backgroundColor.cgColor
        box(0,0,198,734,0,0,0,1,NSColor(hex:0x161b29))
        let logo = NSImageView()
        logo.image = NSImage(systemSymbolName:"waveform.circle.fill",accessibilityDescription:nil)
        logo.contentTintColor = mint
        logo.imageScaling = .scaleProportionallyUpOrDown
        put(logo,17,26,39,39)
        label("AlterEgo",62,31,22)
        label("WORKSPACE",23,109,11,secondary)
        for i in 0..<2 {
            let b = nav[i]
            b.tag = i
            b.icon = ["waveform","record.circle"][i]
            action(b,["Live voice","Record & Play"][i],#selector(navigate(_:)))
            put(b,13,135+CGFloat(i)*50,172,43)
        }
        label("On-device audio",22,658,13,mint,0,1)
        label("AlterEgo   /   v0.5.0",22,681,12,secondary,0,1)
        heading.font = .systemFont(ofSize:28,weight:.bold)
        put(heading,228,24,390,40)
        search.placeholderString = "Search voices"
        search.delegate = self
        search.controlSize = .large
        put(search,756,26,232,34,1)
        label("Voice library",229,87,17)
        scroll.drawsBackground = false
        scroll.documentView = library
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        put(scroll,229,121,760,145,0,0,1)
        for (i,v) in Voice.presets.enumerated() {
            let b = Tile()
            b.tag = i
            b.card = true
            action(b,v.title,#selector(selectVoice(_:)))
            library.addSubview(b)
            cards.append(b)
        }
        library.addSubview(empty)
        box(229,278,422,228,0,0,0.56,0.65)
        label("Voice controls",249,299,17)
        action(saveSetting,"Save",#selector(saveTuning))
        saveSetting.contentTintColor = mint
        put(saveSetting,500,295,64,28,0.56)
        let reset = NSButton()
        action(reset,"Reset",#selector(resetTuning))
        reset.contentTintColor = mint
        put(reset,567,295,67,28,0.56)
        for (i,s) in [pitch,tone,resonance].enumerated() {
            let y = 350+CGFloat(i)*54, stretch = Double(i)*0.25
            let name = ["Pitch","Brightness","Resonance"][i]
            label(name,249,y,13,.white,0,stretch)
            s.setAccessibilityLabel(name)
            s.minValue = -6
            s.maxValue = 6
            s.trackFillColor = mint
            s.target = self
            s.action = #selector(tune)
            s.isContinuous = true
            put(s,347,y-4,205,25,0,stretch,0.56)
            let value = values[i]
            value.alignment = .right
            value.font = .monospacedDigitSystemFont(ofSize:13,weight:.medium)
            value.textColor = mint
            put(value,554,y,76,20,0.56,stretch)
        }
        let before = root.subviews.count
        box(667,278,322,228,0.56,0,0.44,0.65)
        label("Audio routing",687,299,17,.white,0.56)
        label("Input   ·   System microphone",687,341,13,secondary,0.56)
        output.setAccessibilityLabel("Audio output")
        output.target = self
        output.action = #selector(update)
        put(output,684,374,246,30,0.56,0,0.44)
        action(refresh,"↻",#selector(reloadDevices))
        refresh.font = .systemFont(ofSize:20)
        refresh.toolTip = "Refresh audio devices"
        put(refresh,933,371,36,32,1)
        let hint = NSTextField(wrappingLabelWithString:"Preview with headphones at low volume. For calls, use BlackHole 2ch here and as the call microphone.")
        hint.textColor = secondary
        hint.font = .systemFont(ofSize:12)
        put(hint,687,418,278,66,0.56,0,0.44)
        liveViews = Array(root.subviews.dropFirst(before))
        buildRecorder()
        box(229,522,760,180,0,0.65,1,0.35)
        delay.font = .monospacedDigitSystemFont(ofSize:14,weight:.semibold)
        details.font = .monospacedDigitSystemFont(ofSize:12,weight:.regular)
        details.textColor = secondary
        put(delay,249,540,420,23,0,0.65)
        put(details,249,566,420,20,0,0.65)
        bar.isIndeterminate = false
        bar.minValue = -70
        bar.maxValue = 0
        bar.doubleValue = -70
        put(signalTitle,249,596,365,20,0,0.75)
        signalTitle.textColor = secondary
        put(scope,249,635,719,50,0,0.92,1)
        put(seek,246,614,725,18,0,0.90,1)
        seek.target = self
        seek.action = #selector(scrub)
        seek.isContinuous = true
        seek.setAccessibilityLabel("Playback position")
        status.maximumNumberOfLines = 2
        status.cell?.wraps = true
        status.font = .systemFont(ofSize:12,weight:.medium)
        status.textColor = mint
        put(status,673,537,300,36,1,0.65)
        action(mute,"Mute",#selector(toggleMute))
        put(mute,681,575,108,42,1,0.8)
        action(start,"Start voice",#selector(toggle))
        start.primary = true
        put(start,801,575,166,42,1,0.8)
        voice.selectedSegment = 0
        preset()
        reloadDevices()
        navigate(nav[0])
        arrange()
        window.delegate = self
    }
    func controlTextDidChange(_ obj:Notification) { filterCards() }
    func filterCards() {
        let width = scroll.contentSize.width
        let visible = cards.filter { search.stringValue.isEmpty || $0.title.localizedCaseInsensitiveContains(search.stringValue) }
        let w = (width-48)/4
        library.frame = NSRect(x:0,y:0,width:max(width,CGFloat(visible.count)*(w+16)-16),height:130)
        for b in cards { b.isHidden = true }
        for (i,b) in visible.enumerated() {
            b.isHidden = false
            b.frame = NSRect(x:CGFloat(i)*(w+16),y:0,width:w,height:130)
        }
        empty.isHidden = !visible.isEmpty
        empty.frame = NSRect(x:0,y:40,width:400,height:28)
    }
    @objc func selectVoice(_ b:Tile) { voice.selectedSegment = b.tag; preset(); if recordingPage { compare.selectedSegment = 1; changeMode() } }
    @objc func navigate(_ b:Tile) {
        guard !pending, active == nil else { return }
        if recordingPage != (b.tag == 1) { stop(); endPlayback() }
        recordingPage = b.tag == 1
        if recordingPage { waveform() } else { scope.reset(); delay.stringValue = "Local delay   —" }
        for n in nav { n.selected = n === b }
        details.stringValue = recordingPage ? "Two originals in memory · 15 s each" : "Start voice to see live measurements"
        heading.stringValue = recordingPage ? "Record & Play" : "Live voice"
        for v in liveViews { v.isHidden = recordingPage }
        for v in recordViews { v.isHidden = !recordingPage }
        mute.isHidden = recordingPage
        seek.isHidden = !recordingPage
        signalTitle.stringValue = recordingPage ? "Original waveform" : "Processed signal"
        status.stringValue = recordingPage ? "Ready to record" : "Idle"
        update()
    }
}
