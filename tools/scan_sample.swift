// Legacy sample libraries list original dimensions next to downsized copies.
// Make a temporary manifest using the pixels actually available to the test.
import Foundation
import ImageIO

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let dest = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
try FileManager.default.createSymbolicLink(at: dest.appendingPathComponent("media"), withDestinationURL: root)
let manifest = try String(contentsOf: root.appendingPathComponent("list.tsv"), encoding: .utf8)
var sizes = [String: (Int, Int)]()
var output = ""
for line in manifest.split(separator: "\n") {
    var row = String(line).components(separatedBy: "\t")
    let path = row[8]
    if !path.isEmpty {
        if sizes[path] == nil, (Int(row[5]) ?? 0) & 32 == 0,
           let source = CGImageSourceCreateWithURL(root.appendingPathComponent(path) as CFURL, nil),
           let data = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
           let width = data[kCGImagePropertyPixelWidth as String] as? Int,
           let height = data[kCGImagePropertyPixelHeight as String] as? Int {
            let rotated = (data[kCGImagePropertyOrientation as String] as? Int ?? 1) >= 5
            sizes[path] = rotated ? (height, width) : (width, height)
        }
        if let (w, h) = sizes[path] { row[3] = String(w); row[4] = String(h) }
        row[8] = "media/" + path
    }
    output += row.joined(separator: "\t") + "\n"
}
try output.write(to: dest.appendingPathComponent("list.tsv"), atomically: true, encoding: .utf8)
