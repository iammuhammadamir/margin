import AppKit
for scale in [1,2] {
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:620*scale,pixelsHigh:380*scale,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(scale),y: CGFloat(scale))
    NSColor(red:0.98,green:0.97,blue:0.94,alpha:1).setFill()
    NSRect(x:0,y:0,width:620,height:380).fill()
    let ink=NSColor(red:0.1,green:0.27,blue:0.24,alpha:1)
    func center(_ s:String,_ y:Double,_ font:NSFont){
        let a:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:ink]
        let v=s as NSString
        v.draw(at:NSPoint(x:310-v.size(withAttributes:a).width/2,y:y),withAttributes:a)
    }
    center("Margin",287,.systemFont(ofSize:39,weight:.semibold))
    center("Drag Margin to Applications",258,.systemFont(ofSize:17))
    center("⟶",151,.systemFont(ofSize:48))
    center("Open Margin, then press ⌘; to show or hide your pads.",27,.systemFont(ofSize:14,weight:.medium))
    let name = scale == 1 ? "background.png":"background@2x.png"
    try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/dmg/"+name))
}
