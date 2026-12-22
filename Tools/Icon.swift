import Foundation
func chunk(_ tag: String, _ bytes: Data) -> Data {
    var size = UInt32(bytes.count + 8).bigEndian
    return Data(tag.utf8) + withUnsafeBytes(of: &size) { Data($0) } + bytes
}
let root = URL(fileURLWithPath:CommandLine.arguments[1])
var body = Data()
for (i,size) in [16,32,128,256,512].enumerated() {
    for retina in [false,true] {
        let tag = (retina ? ["ic11","ic12","ic13","ic14","ic10"] : ["icp4","icp5","ic07","ic08","ic09"])[i]
        let name = "icon_\(size)x\(size)" + (retina ? "@2x" : "") + ".png"
        body += chunk(tag, try Data(contentsOf:root.appendingPathComponent(name)))
    }
}
try chunk("icns", body).write(to: URL(fileURLWithPath:CommandLine.arguments[2]))
