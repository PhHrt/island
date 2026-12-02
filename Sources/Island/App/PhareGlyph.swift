import AppKit

/// Le phare de l'icône, sans fond : symbole de la barre de menus (image « modèle », qui prend la couleur de la barre).
/// Mêmes tracés que Resources/Icon/phare-icon.svg (repère de 1 024 points), redessinés ici pour rester nets.
enum PhareGlyph {
    /// Cadre du phare dans le repère de l'icône.
    private static let bounds = NSRect(x: 416, y: 150, width: 206, height: 704)

    static func image(height: CGFloat) -> NSImage {
        let scale = height / bounds.height
        let size = NSSize(width: ceil(bounds.width * scale) + 2, height: height)
        let image = NSImage(size: size, flipped: true) { _ in
            let t = NSAffineTransform()
            t.translateX(by: 1 - bounds.minX * scale, yBy: -bounds.minY * scale)
            t.scale(by: scale)
            NSColor.black.setFill()
            for path in paths(minimumSpire: 1.2 / scale) {
                path.transform(using: t as AffineTransform)
                path.fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func paths(minimumSpire: CGFloat) -> [NSBezierPath] {
        func p(_ build: (NSBezierPath) -> Void) -> NSBezierPath { let b = NSBezierPath(); build(b); return b }
        // L'aiguille, très fine dans l'icône, garde au moins un pixel visible en petit.
        let spireWidth = max(8, minimumSpire)
        let spire = NSBezierPath(rect: NSRect(x: 512 - spireWidth / 2, y: 150, width: spireWidth, height: 70))
        let roof = p { $0.move(to: NSPoint(x: 462, y: 268)); $0.line(to: NSPoint(x: 512, y: 212)); $0.line(to: NSPoint(x: 562, y: 268)); $0.close() }
        let lantern = NSBezierPath(rect: NSRect(x: 480, y: 266, width: 64, height: 66))
        lantern.append(NSBezierPath(rect: NSRect(x: 500, y: 278, width: 24, height: 42)))
        lantern.windingRule = .evenOdd
        let gallery = NSBezierPath(rect: NSRect(x: 452, y: 332, width: 120, height: 26))
        let upper = p {
            $0.move(to: NSPoint(x: 474, y: 358)); $0.line(to: NSPoint(x: 550, y: 358)); $0.line(to: NSPoint(x: 575.5, y: 540))
            $0.curve(to: NSPoint(x: 442.8, y: 632), controlPoint1: NSPoint(x: 540, y: 574), controlPoint2: NSPoint(x: 492, y: 608))
            $0.close()
        }
        let stroke = p {
            $0.move(to: NSPoint(x: 589.5, y: 640)); $0.line(to: NSPoint(x: 606, y: 760))
            $0.curve(to: NSPoint(x: 424, y: 852), controlPoint1: NSPoint(x: 560, y: 816), controlPoint2: NSPoint(x: 500, y: 846))
            $0.curve(to: NSPoint(x: 589.5, y: 640), controlPoint1: NSPoint(x: 470, y: 830), controlPoint2: NSPoint(x: 520, y: 790))
            $0.close()
        }
        return [spire, roof, lantern, gallery, upper, stroke]
    }
}
