import AppKit
let artwork = NSImage(contentsOfFile: "Assets/SysEye.png")!
let output = URL(fileURLWithPath:".build/SysEye.iconset")
try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
for side in [16,32,128,256,512] {
    for scale in 1...2 {
        let n = side*scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        let inset = CGFloat(n)*0.046
        let rect = NSRect(x:inset,y:inset,width:CGFloat(n)-2*inset,height:CGFloat(n)-2*inset)
        artwork.draw(in:rect,from:.zero,operation:.copy,fraction:1)
        NSGraphicsContext.current = nil
        try rep.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent("icon_\(side)x\(side)\(scale == 2 ? "@2x" : "").png"))
    }
}
func record(_ type:String,_ data:Data) -> Data {
    var n = UInt32(data.count+8).bigEndian
    return Data(type.utf8) + Data(bytes:&n,count:4) + data
}
var entries = Data()
for (key,n) in [("icp4",16),("icp5",32),("ic07",128),("ic08",256),("ic09",512)] {
    entries += record(key, try Data(contentsOf:output.appendingPathComponent("icon_\(n)x\(n).png")))
}
for (key,n) in [("ic11",16),("ic12",32),("ic13",128),("ic14",256),("ic10",512)] {
    entries += record(key, try Data(contentsOf:output.appendingPathComponent("icon_\(n)x\(n)@2x.png")))
}
try record("icns",entries).write(to:URL(fileURLWithPath:".build/SysEye.icns"))
