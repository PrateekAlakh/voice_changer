import CoreGraphics
import ImageIO
import Foundation
for point in [16,32,128,256,512] {
    for scale in [1,2] {
        let n = point*scale
        let ctx = CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x:CGFloat(n)/100,y:CGFloat(n)/100)
        ctx.addPath(CGPath(roundedRect:CGRect(x:7,y:7,width:86,height:86),cornerWidth:20,cornerHeight:20,transform:nil))
        ctx.setFillColor(red:0.08,green:0.10,blue:0.16,alpha:1)
        ctx.fillPath()
        ctx.setFillColor(red:0.37,green:0.91,blue:0.78,alpha:1)
        ctx.fillEllipse(in:CGRect(x:17,y:17,width:66,height:66))
        ctx.setLineCap(.round)
        ctx.setLineWidth(4)
        ctx.setStrokeColor(red:0.06,green:0.08,blue:0.12,alpha:1)
        for (i,h) in [5,12,19,9,14,6,3].enumerated() {
            ctx.move(to:CGPoint(x:29+7*i,y:50-h))
            ctx.addLine(to:CGPoint(x:29+7*i,y:50+h))
            ctx.strokePath()
        }
        let path = CommandLine.arguments[1]+"/icon_\(point)x\(point)"+(scale==2 ? "@2x":"")+".png"
        let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath:path) as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dest,ctx.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(dest))
    }
}
