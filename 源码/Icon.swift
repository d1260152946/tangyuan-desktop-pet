import Foundation
func number(_ x:Int) -> Data {
    var b = UInt32(x).bigEndian
    return Data(bytes:&b,count:4)
}
func block(_ type:String,_ data:Data) -> Data {
    Data(type.utf8) + number(data.count+8) + data
}
var content = Data()
for (kind,size) in [("icp4","16x16"),("icp5","32x32"),("ic11","16x16@2x"),("ic12","32x32@2x"),("ic07","128x128"),("ic13","128x128@2x"),("ic08","256x256"),("ic14","256x256@2x"),("ic09","512x512"),("ic10","512x512@2x")] {
    let data = try Data(contentsOf:URL(fileURLWithPath:"源码/Pet.iconset/icon_\(size).png"))
    content += block(kind,data)
}
try block("icns",content).write(to:URL(fileURLWithPath:"汤圆桌宠.app/Contents/Resources/Pet.icns"))
