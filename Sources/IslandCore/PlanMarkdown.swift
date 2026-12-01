import Foundation

/// Découpe le plan Markdown de Claude Code en blocs simples à afficher dans l'île : titres, listes, code,
/// paragraphes. La mise en forme dans une ligne (gras, `code`, liens) est laissée à l'affichage.
public enum PlanMarkdown {
    public enum Block: Equatable, Sendable {
        case heading(level: Int, text: String)
        /// Élément de liste ; `marker` vaut « • » ou « 3. », `indent` compte les niveaux.
        case item(marker: String, indent: Int, text: String)
        case code(String)
        case paragraph(String)
        case rule
    }

    public static func blocks(_ markdown: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        var code: [String]?

        func flushParagraph() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))) }
            paragraph = []
        }

        for raw in markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if let lines = code {
                    blocks.append(.code(lines.joined(separator: "\n")))
                    code = nil
                } else {
                    flushParagraph()
                    code = []
                }
                continue
            }
            if code != nil { code?.append(raw); continue }
            if line.isEmpty { flushParagraph(); continue }
            if line.allSatisfy({ $0 == "-" || $0 == "*" || $0 == "_" }), line.count >= 3 {
                flushParagraph(); blocks.append(.rule); continue
            }
            if let hashes = line.firstIndex(where: { $0 != "#" }), line.hasPrefix("#"), line[hashes] == " " {
                flushParagraph()
                let level = line.distance(from: line.startIndex, to: hashes)
                blocks.append(.heading(level: min(level, 4), text: String(line[hashes...]).trimmingCharacters(in: .whitespaces)))
                continue
            }
            let indent = (raw.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }) / 2
            if let rest = bulletText(line) {
                flushParagraph()
                blocks.append(.item(marker: "•", indent: indent, text: rest))
                continue
            }
            if let (number, rest) = numberedText(line) {
                flushParagraph()
                blocks.append(.item(marker: "\(number).", indent: indent, text: rest))
                continue
            }
            paragraph.append(line)
        }
        if let lines = code { blocks.append(.code(lines.joined(separator: "\n"))) }
        flushParagraph()
        return blocks
    }

    /// Titre du plan : le premier titre, sinon la première ligne.
    public static func title(_ markdown: String) -> String {
        for block in blocks(markdown) {
            switch block {
            case .heading(_, let text): return text
            case .paragraph(let text), .item(_, _, let text): return String(text.prefix(80))
            default: continue
            }
        }
        return "Plan"
    }

    static func bulletText(_ line: String) -> String? {
        for prefix in ["- [ ] ", "- [x] ", "- ", "* ", "+ "] where line.hasPrefix(prefix) {
            return String(line.dropFirst(prefix.count))
        }
        return nil
    }

    static func numberedText(_ line: String) -> (Int, String)? {
        let digits = line.prefix { $0.isNumber }
        guard !digits.isEmpty, let n = Int(digits) else { return nil }
        let rest = line.dropFirst(digits.count)
        guard rest.hasPrefix(". ") || rest.hasPrefix(") ") else { return nil }
        return (n, String(rest.dropFirst(2)))
    }
}
