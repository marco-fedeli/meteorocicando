// Genera l'icona base 1024x1024: nuvola con sole su sfondo blu. Uso: make_icon out.png
import AppKit
let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
let r = NSRect(x: 100, y: 100, width: 824, height: 824)
let p = NSBezierPath(roundedRect: r, xRadius: 185, yRadius: 185)
NSGradient(colors: [NSColor(red: 0.20, green: 0.55, blue: 0.98, alpha: 1), NSColor(red: 0.08, green: 0.25, blue: 0.70, alpha: 1)])!.draw(in: p, angle: -90)
let cfg = NSImage.SymbolConfiguration(pointSize: 520, weight: .regular).applying(.init(paletteColors: [.white, NSColor(red: 1, green: 0.82, blue: 0.2, alpha: 1)]))
let sym = NSImage(systemSymbolName: "cloud.sun.fill", accessibilityDescription: nil)!.withSymbolConfiguration(cfg)!
let sz = sym.size
sym.draw(in: NSRect(x: (S - sz.width) / 2, y: (S - sz.height) / 2, width: sz.width, height: sz.height))
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
