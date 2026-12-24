// Prints the text lines of a PDF: "page<TAB>top<TAB>text" per line, top
// of the line's glyph bounds in twips from the top of the page. The last
// line is "pages N".
//
//   swift tool/pdf_lines.swift FILE.pdf > LINES.txt
//
// Used with tool/word_compare.dart to compare the layout with Word or
// LibreOffice (macOS, PDFKit). Characters are grouped into lines by the
// bottom of their bounds (lines of one paragraph format share it), so that
// runs with other formatting do not split a line; a gap of more than
// 0.8 pt between characters is taken as a space.

import Foundation
import PDFKit

guard CommandLine.arguments.count == 2,
      let document = PDFDocument(url: URL(fileURLWithPath: CommandLine.arguments[1])) else {
    FileHandle.standardError.write("usage: swift pdf_lines.swift FILE.pdf\n".data(using: .utf8)!)
    exit(64)
}
for index in 0..<document.pageCount {
    guard let page = document.page(at: index) else { continue }
    let box = page.bounds(for: .mediaBox)
    // Characters with their bounds, one selection each (page.string and
    // characterBounds(at:) do not always use the same indices); whitespace
    // only separates words.
    var chars: [(c: Character, bounds: CGRect)] = []
    for i in 0..<page.numberOfCharacters {
        guard let selection = page.selection(for: NSRange(location: i, length: 1)),
              let string = selection.string, let c = string.first else { continue }
        let bounds = selection.bounds(for: page)
        if c.isWhitespace || c.isNewline || bounds.isEmpty || bounds.width <= 0 { continue }
        // A line end can select the last character again. The letters of a
        // ligature (fi, ti) have the same bounds, too, but differ (of ff
        // only one is left).
        if let last = chars.last, last.bounds == bounds, last.c == c { continue }
        chars.append((c, bounds))
    }
    // Group by line: a character belongs to a line whose vertical range overlaps its middle.
    var lines: [(top: CGFloat, bottom: CGFloat, chars: [(c: Character, bounds: CGRect)])] = []
    for ch in chars {
        let mid = ch.bounds.midY
        if let k = lines.firstIndex(where: { mid <= $0.top && mid >= $0.bottom }) {
            lines[k].chars.append(ch)
            lines[k].top = max(lines[k].top, ch.bounds.maxY)
        } else {
            lines.append((ch.bounds.maxY, ch.bounds.minY, [ch]))
        }
    }
    lines.sort { $0.top > $1.top }
    for line in lines {
        let sorted = line.chars.sorted { $0.bounds.minX < $1.bounds.minX }
        var out = ""
        var lastRight: CGFloat? = nil
        for ch in sorted {
            // A gap of more than 0.8 pt is a space (a space in justified
            // text is at least 3/4 of its width, about 2 pt in 11 pt text).
            if let r = lastRight, ch.bounds.minX - r > 0.8 { out += " " }
            out.append(ch.c)
            lastRight = ch.bounds.maxX
        }
        print("\(index + 1)\t\(Int(((box.maxY - line.top) * 20).rounded()))\t\(out)")
    }
}
print("pages \(document.pageCount)")
