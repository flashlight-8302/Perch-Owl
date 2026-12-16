import Foundation

struct SummaryLine: Identifiable {
    let id: Int
    let content: AttributedString
    let heading: Bool
    let pending: Bool
    var plain: String { String(content.characters) }

    // Keep all model output inert. Styling is local and the original remains available.
    static func parse(_ raw:String) -> [Self] {
        raw.split(whereSeparator:\.isNewline).enumerated().compactMap { index, part in
            var line = part.trimmingCharacters(in:.whitespaces)
            guard !line.isEmpty else { return nil }
            let heading = line.range(of:#"^#{1,6}\s+"#,options:.regularExpression) != nil
            let pattern = heading ? #"^#{1,6}\s+"# : #"^(?:[-+*•·▪]|\d{1,3}[.、)])\s+"#
            line = line.replacingOccurrences(of:pattern,with:"",options:.regularExpression)
            var text = (try? AttributedString(markdown:line,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace))) ?? AttributedString(line)
            text.link = nil
            let visible = String(text.characters)
            let pending = ["待办","下一步","待确认","待处理","[ ]","To do","Next steps","TODO","Action items"].contains {
                visible == $0 || visible.hasPrefix($0+"：") || visible.hasPrefix($0+":") || visible.hasPrefix($0+" ")
            }
            return Self(id:index,content:text,heading:heading,pending:pending)
        }
    }
}

/// Use the model's explicit highlights when available. Older summaries get a
/// short extract from the stored text, never another model request.
struct SummaryDigest {
    let points: [SummaryLine]
    let shortened: Bool
    var copyText: String { points.map { "• " + $0.plain }.joined(separator:"\n") }

    init(_ raw:String) {
        let lines = SummaryLine.parse(raw)
        let body = lines.filter { !$0.heading }
        var candidates = body.isEmpty ? lines : body
        if let start = lines.firstIndex(where:{ $0.heading && ["要点","Highlights"].contains($0.plain) }) {
            let highlights = lines.dropFirst(start + 1).prefix(while:{ !$0.heading })
            if !highlights.isEmpty { candidates = Array(highlights) }
        }
        var selected = Array(candidates.prefix(3))
        // Preserve an explicit next step even when it appears under a later heading.
        if !selected.contains(where:\.pending) {
            var inTasks = false
            for line in lines {
                if line.heading { inTasks = line.pending; continue }
                guard (line.pending || inTasks), !selected.contains(where:{ $0.plain == line.plain }) else { continue }
                let item = line.pending ? line : SummaryLine(id:line.id,content:AttributedString(ui("待办 · ") + line.plain),
                                                            heading:false,pending:true)
                if selected.count == 3 { selected.removeLast() }
                selected.append(item)
                break
            }
        }
        var changed = lines.count > selected.count
        points = selected.map { item in
            let plain = item.plain
            guard plain.count > 64 else { return item }
            changed = true
            let first = plain.prefix(64)
            let boundary = first.lastIndex(where:{ "。！？!?".contains($0) })
            let excerpt = boundary.map { String(first[...$0]) } ?? String(first) + "…"
            return SummaryLine(id:item.id,content:AttributedString(excerpt),heading:false,pending:item.pending)
        }
        shortened = changed
    }
}
