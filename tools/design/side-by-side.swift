#!/usr/bin/env swift
// Puts design images next to simulator screenshots in labeled PNG pages (design ← → app).
//
// Usage:
//   swift tools/design/side-by-side.swift [--labels <left> <right>] [--per-page <n>] <out.png> <name> <design.png> <app.png> [<name> <design.png> <app.png> ...]
// Example:
//   swift tools/design/side-by-side.swift Screenshots/Favorites/ui/compare.png \
//     Menu Design/screens/01-menu.png Screenshots/Favorites/ui/01-menu.png \
//     Favorites Design/screens/11-favorites.png Screenshots/Favorites/ui/11-favorites.png
//
// Pages: at most `--per-page` pairs per image (default 2). One page is written to <out.png>;
// more are written as <out>-1.png, <out>-2.png, … — open every page it prints. Images sent to
// a model are shrunk to about 1,568 px on the long edge, so a page with many stacked screens
// becomes too small to compare; 2 per page keeps each screenshot about 700 px tall.
// A missing image is drawn as a gray "missing" box instead of failing.
// `--labels <left> <right>` renames the two column headers, e.g.
//   --labels "Before" "After"   (old vs new design, /ios-design-update)
//   --labels "English" "Khmer"  (one language vs another, /ios-localize)
import AppKit

var args = Array(CommandLine.arguments.dropFirst())
var leftLabel = "Design", rightLabel = "App (simulator)"
var perPage = 2
while let flag = args.first, flag.hasPrefix("--") {
    if flag == "--labels", args.count >= 3 {
        leftLabel = args[1]; rightLabel = args[2]
        args.removeFirst(3)
    } else if flag == "--per-page", args.count >= 2, let n = Int(args[1]), n > 0 {
        perPage = n
        args.removeFirst(2)
    } else {
        break
    }
}
guard args.count >= 4, (args.count - 1) % 3 == 0 else {
    FileHandle.standardError.write("usage: side-by-side.swift [--labels <left> <right>] [--per-page <n>] <out.png> <name> <design.png> <app.png> [...]\n".data(using: .utf8)!)
    exit(1)
}

struct Row { let name: String; let design: NSImage?; let app: NSImage? }
func load(_ path: String) -> NSImage? {
    guard let img = NSImage(contentsOfFile: path), let rep = img.representations.first else { return nil }
    img.size = NSSize(width: rep.pixelsWide, height: rep.pixelsHigh)   // use real pixels, not points
    return img
}
var rows: [Row] = []
for i in stride(from: 1, to: args.count, by: 3) {
    rows.append(Row(name: args[i], design: load(args[i + 1]), app: load(args[i + 2])))
}

let imageH: CGFloat = 900, gap: CGFloat = 24, labelH: CGFloat = 40, headerH: CGFloat = 50
func width(_ img: NSImage?) -> CGFloat {
    guard let img, img.size.height > 0 else { return imageH * 0.46 }
    return imageH * img.size.width / img.size.height
}
// Same column width on every page, so pages line up.
let colW = rows.map { max(width($0.design), width($0.app)) }.max() ?? imageH * 0.46
let canvasW = gap * 3 + colW * 2

func text(_ s: String, at p: NSPoint, size: CGFloat, bold: Bool = false, color: NSColor = .black) {
    let font = bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
    (s as NSString).draw(at: p, withAttributes: [.font: font, .foregroundColor: color])
}

func render(_ page: ArraySlice<Row>, pageNumber: Int, pageCount: Int, to path: String) -> Bool {
    let canvasH = headerH + CGFloat(page.count) * (labelH + imageH + gap) + gap
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvasW), pixelsHigh: Int(canvasH),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return false }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // AppKit's origin is bottom-left; convert from a top-left layout.
    func flip(_ y: CGFloat, _ h: CGFloat) -> CGFloat { canvasH - y - h }

    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: canvasW, height: canvasH).fill()
    text(leftLabel, at: NSPoint(x: gap, y: flip(12, 30)), size: 26, bold: true)
    text(rightLabel, at: NSPoint(x: gap * 2 + colW, y: flip(12, 30)), size: 26, bold: true)
    if pageCount > 1 {
        text("page \(pageNumber)/\(pageCount)", at: NSPoint(x: canvasW - 150, y: flip(14, 26)), size: 20, color: .gray)
    }

    var y = headerH
    for row in page {
        text(row.name, at: NSPoint(x: gap, y: flip(y + 6, 26)), size: 22, bold: true, color: .darkGray)
        y += labelH
        for (col, img) in [row.design, row.app].enumerated() {
            let x = gap + CGFloat(col) * (colW + gap)
            let frame = NSRect(x: x, y: flip(y, imageH), width: width(img), height: imageH)
            if let img {
                img.draw(in: frame)
                NSColor.lightGray.setStroke()
                NSBezierPath(rect: frame).stroke()
            } else {
                NSColor(white: 0.9, alpha: 1).setFill()
                frame.fill()
                text("missing", at: NSPoint(x: x + 20, y: frame.midY), size: 24, color: .gray)
            }
        }
        y += imageH + gap
    }
    NSGraphicsContext.restoreGraphicsState()

    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let png = rep.representation(using: .png, properties: [:]) else { return false }
    do { try png.write(to: url) } catch {
        FileHandle.standardError.write("could not write \(path): \(error)\n".data(using: .utf8)!)
        return false
    }
    return true
}

let out = args[0]
let pageCount = (rows.count + perPage - 1) / perPage
func pagePath(_ n: Int) -> String {
    guard pageCount > 1 else { return out }
    let url = URL(fileURLWithPath: out)
    let ext = url.pathExtension.isEmpty ? "png" : url.pathExtension
    return url.deletingPathExtension().path + "-\(n)." + ext
}
// Remove files left over from an earlier run with a different page count.
if pageCount > 1 { try? FileManager.default.removeItem(atPath: out) }
var stale = pageCount > 1 ? pageCount + 1 : 1
while FileManager.default.fileExists(atPath: URL(fileURLWithPath: out).deletingPathExtension().path + "-\(stale).png") {
    try? FileManager.default.removeItem(atPath: URL(fileURLWithPath: out).deletingPathExtension().path + "-\(stale).png")
    stale += 1
}

for n in 1...pageCount {
    let start = (n - 1) * perPage
    let page = rows[start..<min(start + perPage, rows.count)]
    let path = pagePath(n)
    guard render(page, pageNumber: n, pageCount: pageCount, to: path) else { exit(1) }
    print("wrote \(path) (\(page.map(\.name).joined(separator: ", ")))")
}
if pageCount > 1 { print("\(rows.count) screens on \(pageCount) pages — open every page") }
