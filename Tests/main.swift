import AVFoundation
for (index,voice) in Voice.presets.enumerated() {
  for fundamental in [95.0, 115, 135, 150, 175, 200, 235, 260] {
    let s = PitchStream()
    s.style = index
    s.pitch = Float(voice.pitch * 100)
    var samples = [Float]()
    for b in 0..<200 {
        let input = (0..<256).map { 0.2 * sin(Float(b*256+$0) * .pi * Float(fundamental) / 24000) }
        var out = [Float](repeating:0,count:256)
        s.push(input,256,AudioTimeStamp())
        s.render(&out,256,AudioTimeStamp())
        samples += out
    }
    let hz = (12000..<36000).filter { samples[$0] <= 0 && samples[$0+1] > 0 }.count * 2
    print(voice.title,fundamental,hz)
    precondition(abs(Double(hz)-fundamental*pow(2,voice.pitch/12)) < 6)
}
}
