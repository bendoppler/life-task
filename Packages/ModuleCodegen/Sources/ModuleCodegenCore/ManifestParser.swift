/// Strict, line-based reader for modules.yml. Accepts only the grammar in the spec; no YAML library.
public enum ManifestParser {
    /// Every error message the parser can produce.
    enum Message {
        static func unknownKey(_ key: String) -> String { "unknown key '\(key)'" }
        static func missingKey(_ key: String) -> String { "missing key '\(key)'" }
        static func duplicateKey(_ key: String) -> String { "duplicate key '\(key)'" }
        static func duplicate(_ kind: String, _ name: String) -> String { "duplicate \(kind) '\(name)'" }
        static func notIdentifier(_ value: String) -> String { "'\(value)' is not a Swift identifier" }
        static func collides(_ value: String) -> String { "'\(value)' collides with a generated type" }
        static let tab = "tab used for indentation"
        static let indentation = "unexpected indentation"
        static let keyValue = "expected 'key: value'"
        static let listValue = "expected '[]' or a block list"
    }

    /// Names the generated code cannot declare as a property or session case.
    static let unusableNames: Set<String> = ["self", "Self", "rawValue", "init"]

    /// Types the generated file declares or imports; a protocol or module of this name would not compile.
    static let generatedTypeNames: Set<String> = ["Modules", "ModuleStream", "ModuleRegistration", "AppSession", "ModuleBridge"]

    private static let moduleKeys = ["protocol", "module", "package", "protocolPackage"]

    private enum Section { case modules, sessions }

    private struct State {
        var modules: [ModuleEntry] = []
        var sessions: [String] = []
        var section: Section?
        var isBlock = false
        var seenSections: Set<String> = []
        var fields: [String: String] = [:]
        var itemLine = 0
        var inItem = false
        var protocols: Set<String> = []
        var moduleNames: Set<String> = []
        var sessionNames: Set<String> = []

        mutating func finishItem() throws(CodegenError) {
            guard inItem else { return }
            inItem = false
            for key in ManifestParser.moduleKeys where fields[key] == nil {
                throw CodegenError(line: itemLine, message: Message.missingKey(key))
            }
            modules.append(ModuleEntry(
                protocolName: fields["protocol"]!, module: fields["module"]!,
                package: fields["package"]!, protocolPackage: fields["protocolPackage"]!,
                line: itemLine
            ))
            fields = [:]
        }

        mutating func setField(_ key: String, _ value: String, line: Int) throws(CodegenError) {
            guard ManifestParser.moduleKeys.contains(key) else {
                throw CodegenError(line: line, message: Message.unknownKey(key))
            }
            guard fields[key] == nil else {
                throw CodegenError(line: line, message: Message.duplicateKey(key))
            }
            try ManifestParser.requireIdentifier(value, line: line)
            if key == "protocol" || key == "module" {
                guard !ManifestParser.generatedTypeNames.contains(value) else {
                    throw CodegenError(line: line, message: Message.collides(value))
                }
            }
            if key == "protocol" {
                guard protocols.insert(value).inserted else {
                    throw CodegenError(line: line, message: Message.duplicate("protocol", value))
                }
            } else if key == "module" {
                guard moduleNames.insert(value).inserted else {
                    throw CodegenError(line: line, message: Message.duplicate("module", value))
                }
            }
            fields[key] = value
        }
    }

    public static func parse(_ text: String) throws(CodegenError) -> Manifest {
        var state = State()
        for (index, rawLine) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            let line = index + 1
            var content = Substring(rawLine)
            if let hash = content.firstIndex(of: "#") { content = content[..<hash] }
            while let last = content.last, last == " " || last == "\t" || last == "\r" { content.removeLast() }
            guard !content.isEmpty else { continue }

            let body = content.drop { $0 == " " || $0 == "\t" }
            let indentText = content[..<body.startIndex]
            if indentText.contains("\t") { throw CodegenError(line: line, message: Message.tab) }
            let indent = indentText.count

            switch indent {
            case 0:
                try state.finishItem()
                try parseTopLevel(String(body), line: line, state: &state)
            case 2:
                try state.finishItem()
                try parseItem(String(body), line: line, state: &state)
            case 4 where state.inItem:
                let (key, value) = try splitKeyValue(String(body), line: line)
                try state.setField(key, value, line: line)
            default:
                throw CodegenError(line: line, message: Message.indentation)
            }
        }
        try state.finishItem()
        for key in ["modules", "sessions"] where !state.seenSections.contains(key) {
            throw CodegenError(line: lastLineNumber(of: text), message: Message.missingKey(key))
        }
        return Manifest(modules: state.modules, sessions: state.sessions)
    }

    /// 1-based number of the last line; a trailing newline does not start a new line, and an empty text is line 1.
    private static func lastLineNumber(of text: String) -> Int {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let endsWithNewline = lines.count > 1 && lines.last?.isEmpty == true
        return endsWithNewline ? lines.count - 1 : lines.count
    }

    private static func parseTopLevel(_ body: String, line: Int, state: inout State) throws(CodegenError) {
        let (key, value) = try splitKeyValue(body, line: line)
        switch key {
        case "modules": state.section = .modules
        case "sessions": state.section = .sessions
        default: throw CodegenError(line: line, message: Message.unknownKey(key))
        }
        guard state.seenSections.insert(key).inserted else {
            throw CodegenError(line: line, message: Message.duplicateKey(key))
        }
        switch value {
        case "": state.isBlock = true
        case "[]": state.isBlock = false
        default: throw CodegenError(line: line, message: Message.listValue)
        }
    }

    private static func parseItem(_ body: String, line: Int, state: inout State) throws(CodegenError) {
        guard state.isBlock, let section = state.section, body == "-" || body.hasPrefix("- ") else {
            throw CodegenError(line: line, message: Message.indentation)
        }
        let rest = body.dropFirst().drop { $0 == " " }
        switch section {
        case .modules:
            let (key, value) = try splitKeyValue(String(rest), line: line)
            state.inItem = true
            state.itemLine = line
            try state.setField(key, value, line: line)
        case .sessions:
            let name = String(rest)
            try requireIdentifier(name, line: line)
            guard !unusableNames.contains(name) else {
                throw CodegenError(line: line, message: "'\(name)' cannot be used as a session name")
            }
            guard state.sessionNames.insert(name).inserted else {
                throw CodegenError(line: line, message: Message.duplicate("session", name))
            }
            state.sessions.append(name)
        }
    }

    private static func splitKeyValue(_ text: String, line: Int) throws(CodegenError) -> (String, String) {
        guard let colon = text.firstIndex(of: ":") else {
            throw CodegenError(line: line, message: Message.keyValue)
        }
        let key = text[..<colon].trimmingSpaces()
        let value = text[text.index(after: colon)...].trimmingSpaces()
        return (key, value)
    }

    fileprivate static func requireIdentifier(_ value: String, line: Int) throws(CodegenError) {
        guard value != "_", let first = value.unicodeScalars.first,
              first == "_" || first.isASCIILetter,
              value.unicodeScalars.allSatisfy({ $0 == "_" || $0.isASCIILetter || $0.isASCIIDigit })
        else { throw CodegenError(line: line, message: Message.notIdentifier(value)) }
    }
}

private extension Unicode.Scalar {
    var isASCIILetter: Bool { ("A"..."Z").contains(self) || ("a"..."z").contains(self) }
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}

private extension StringProtocol {
    func trimmingSpaces() -> String {
        var s = Substring(self)
        while s.first == " " { s.removeFirst() }
        while s.last == " " { s.removeLast() }
        return String(s)
    }
}
