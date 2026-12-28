import AVFoundation

@main struct Check {
    static func main() {
        let format = AVAudioFormat(standardFormatWithSampleRate:48000,channels:1)!
        let b = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:48000)!
        b.frameLength = 48000
        let input = (0..<48000).map { 0.15 * sin(Float($0)*0.023) }
        input.withUnsafeBufferPointer { b.floatChannelData![0].update(from:$0.baseAddress!,count:48000) }
        let t = Take("Original",format)
        t.append(b)
        let a = Audition(t)
        var out = [Float](repeating:0,count:512)
        for (i,voice) in Voice.presets.enumerated() {
            a.processor.tune(voice.pitch,voice.tone,0,style:i)
            a.set(0.25,original:true,loop:false)
            a.fill(&out,512)
            precondition(out == Array(input[12000..<12512]))
            a.set(-1,original:false,loop:false)
            a.fill(&out,512)
            precondition(out != Array(input[12512..<13024]))
            a.set(-1,original:true,loop:false)
            a.fill(&out,512)
            precondition(out == Array(input[13024..<13536]))
            a.set(0.995,original:true,loop:true)
            a.fill(&out,512)
            precondition(out == Array(input.suffix(240))+Array(input.prefix(272)))
        }
        precondition(input == Array(UnsafeBufferPointer(start:t.audio.floatChannelData![0],count:48000)))
        print("All presets passed A/B position, loop, seek and original preservation checks")
    }
}
