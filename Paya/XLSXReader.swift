import Foundation
import Compression

// MARK: - Tiny .xlsx reader (Dec 27, backlog "MacroFactor .xlsx not supported")
//
// MacroFactor exports Excel files. An .xlsx is a zip of XML files. This reads the
// first sheet into CSV text so the existing NutritionCSVParser can import it.
// Only what a food log needs: shared strings, numbers, inline strings, dates
// written as Excel day numbers in a column whose header says "date".
// Runs off the main thread (called from the import task).

nonisolated enum XLSXReader {

    /// True when the data starts like a zip file ("PK\u{3}\u{4}").
    static func looksLikeXLSX(_ data: Data) -> Bool {
        data.count > 4 && data[data.startIndex] == 0x50 && data[data.startIndex + 1] == 0x4B
            && data[data.startIndex + 2] == 0x03 && data[data.startIndex + 3] == 0x04
    }

    /// First worksheet as CSV text, or nil when the file can't be read.
    static func csv(from data: Data) -> String? {
        guard let files = unzip(data) else { return nil }
        let shared = files["xl/sharedStrings.xml"].map(SharedStrings.parse) ?? []
        let sheetName = files.keys.filter { $0.hasPrefix("xl/worksheets/sheet") && $0.hasSuffix(".xml") }.sorted().first
        guard let name = sheetName, let sheet = files[name] else { return nil }
        let rows = Sheet.parse(sheet, shared: shared)
        guard let header = rows.first else { return nil }
        let dateCols = Set(header.enumerated().filter { $0.element.lowercased().contains("date") }.map(\.offset))
        var out: [String] = []
        for (r, row) in rows.enumerated() {
            let cells = row.enumerated().map { (c, v) -> String in
                var value = v
                if r > 0, dateCols.contains(c), let n = Double(v), n > 20_000, n < 80_000 {
                    value = excelDate(n)
                }
                return quote(value)
            }
            out.append(cells.joined(separator: ","))
        }
        return out.joined(separator: "\n")
    }

    private static func quote(_ s: String) -> String {
        guard s.contains(",") || s.contains("\"") || s.contains("\n") else { return s }
        return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Excel day number (1900 system) to "yyyy-MM-dd HH:mm".
    private static func excelDate(_ n: Double) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let base = cal.date(from: DateComponents(year: 1899, month: 12, day: 30)) ?? Date(timeIntervalSince1970: 0)
        let d = base.addingTimeInterval(n * 86_400)
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: d)
        let y = c.year ?? 2000, m = c.month ?? 1, day = c.day ?? 1, h = c.hour ?? 0, mi = c.minute ?? 0
        let date = "\(y)-" + (m < 10 ? "0\(m)" : "\(m)") + "-" + (day < 10 ? "0\(day)" : "\(day)")
        if h == 0 && mi == 0 { return date }
        return date + " " + (h < 10 ? "0\(h)" : "\(h)") + ":" + (mi < 10 ? "0\(mi)" : "\(mi)")
    }

    // MARK: Zip (central directory; stored or deflate)

    private static func u16(_ b: [UInt8], _ i: Int) -> Int {
        guard i >= 0, i + 1 < b.count else { return 0 }
        return Int(b[i]) | Int(b[i + 1]) << 8
    }
    private static func u32(_ b: [UInt8], _ i: Int) -> Int {
        guard i >= 0, i + 3 < b.count else { return 0 }
        return Int(b[i]) | Int(b[i + 1]) << 8 | Int(b[i + 2]) << 16 | Int(b[i + 3]) << 24
    }

    static func unzip(_ data: Data) -> [String: Data]? {
        let b = [UInt8](data)
        guard b.count > 22 else { return nil }
        // End of central directory: search backward for 0x06054b50.
        var eocd = -1
        var i = b.count - 22
        let stop = max(0, b.count - 65_557)
        while i >= stop {
            if b[i] == 0x50, b[i + 1] == 0x4B, b[i + 2] == 0x05, b[i + 3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { return nil }
        let count = u16(b, eocd + 10)
        var p = u32(b, eocd + 16)
        var files: [String: Data] = [:]
        for _ in 0..<count {
            guard p + 46 <= b.count, u32(b, p) == 0x02014b50 else { break }
            let method = u16(b, p + 10)
            let compSize = u32(b, p + 20)
            let size = u32(b, p + 24)
            let nameLen = u16(b, p + 28), extraLen = u16(b, p + 30), commentLen = u16(b, p + 32)
            let local = u32(b, p + 42)
            guard p + 46 + nameLen <= b.count else { break }
            let name = String(decoding: b[(p + 46)..<(p + 46 + nameLen)], as: UTF8.self)
            p += 46 + nameLen + extraLen + commentLen
            // Only the files we need.
            guard name == "xl/sharedStrings.xml" || name.hasPrefix("xl/worksheets/sheet") else { continue }
            guard local + 30 <= b.count, u32(b, local) == 0x04034b50 else { continue }
            let start = local + 30 + u16(b, local + 26) + u16(b, local + 28)
            guard start >= 0, start + compSize <= b.count, size < 200_000_000 else { continue }
            let raw = Data(b[start..<(start + compSize)])
            if method == 0 { files[name] = raw }
            else if method == 8, let inflated = inflate(raw, size: size) { files[name] = inflated }
        }
        return files.isEmpty ? nil : files
    }

    private static func inflate(_ raw: Data, size: Int) -> Data? {
        guard size > 0 else { return Data() }
        var out = Data(count: size)
        let written = out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) -> Int in
            raw.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int in
                guard let d = dst.bindMemory(to: UInt8.self).baseAddress,
                      let s = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                // COMPRESSION_ZLIB in Apple's Compression is raw deflate, which is what zip uses.
                return compression_decode_buffer(d, size, s, raw.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0 else { return nil }
        return out.prefix(written)
    }

    // MARK: XML

    nonisolated private final class SharedStrings: NSObject, XMLParserDelegate {
        var items: [String] = []
        var current = ""
        var inSI = false, inT = false
        static func parse(_ d: Data) -> [String] {
            let me = SharedStrings()
            let p = XMLParser(data: d); p.delegate = me; p.parse()
            return me.items
        }
        func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            if e == "si" { inSI = true; current = "" }
            if e == "t" { inT = true }
        }
        func parser(_ parser: XMLParser, foundCharacters s: String) { if inSI && inT { current += s } }
        func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            if e == "t" { inT = false }
            if e == "si" { inSI = false; items.append(current) }
        }
    }

    nonisolated private final class Sheet: NSObject, XMLParserDelegate {
        let shared: [String]
        var rows: [[String]] = []
        var row: [Int: String] = [:]
        var col = 0, type = "", value = ""
        var inV = false
        init(shared: [String]) { self.shared = shared }
        static func parse(_ d: Data, shared: [String]) -> [[String]] {
            let me = Sheet(shared: shared)
            let p = XMLParser(data: d); p.delegate = me; p.parse()
            return me.rows
        }
        static func column(_ ref: String) -> Int {
            var n = 0
            for ch in ref.unicodeScalars {
                guard ch.value >= 65 && ch.value <= 90 else { break }
                n = n * 26 + Int(ch.value - 64)
            }
            return max(0, n - 1)
        }
        func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
            switch e {
            case "row": row = [:]
            case "c": col = Sheet.column(a["r"] ?? ""); type = a["t"] ?? ""; value = ""
            case "v", "t": inV = true
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters s: String) { if inV { value += s } }
        func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            switch e {
            case "v", "t": inV = false
            case "c":
                var v = value
                if type == "s", let idx = Int(value), idx >= 0, idx < shared.count { v = shared[idx] }
                if col < 500 { row[col] = v }
            case "row":
                let width = (row.keys.max() ?? -1) + 1
                rows.append((0..<width).map { row[$0] ?? "" })
            default: break
            }
        }
    }
}
