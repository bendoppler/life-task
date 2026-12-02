/// Derives the `Modules` property name from a module class name.
public enum PropertyName {
    public static func make(fromModule name: String) -> String {
        escaped(lowerCamel(stripModuleSuffix(name)))
    }

    /// Wraps a Swift keyword in backticks; any other name is returned unchanged.
    static func escaped(_ name: String) -> String {
        keywords.contains(name) ? "`\(name)`" : name
    }

    private static func stripModuleSuffix(_ name: String) -> String {
        name != "Module" && name.hasSuffix("Module") ? String(name.dropLast("Module".count)) : name
    }

    /// Lower-cases the leading run of capitals, keeping the last capital when a lowercase letter follows it
    /// (`URLSession` becomes `urlSession`, `Vault` becomes `vault`).
    private static func lowerCamel(_ name: String) -> String {
        let chars = Array(name)
        var run = 0
        while run < chars.count, ("A"..."Z").contains(chars[run]) { run += 1 }
        guard run > 0 else { return name }
        let followedByLowercase = run < chars.count && ("a"..."z").contains(chars[run])
        let lowered = followedByLowercase && run > 1 ? run - 1 : run
        return String(chars[..<lowered]).lowercased() + String(chars[lowered...])
    }

    private static let keywords: Set<String> = [
        "associatedtype", "class", "deinit", "enum", "extension", "fileprivate", "func", "import", "init",
        "inout", "internal", "let", "open", "operator", "private", "precedencegroup", "protocol", "public",
        "rethrows", "static", "struct", "subscript", "typealias", "var",
        "break", "case", "catch", "continue", "default", "defer", "do", "else", "fallthrough", "for", "guard",
        "if", "in", "repeat", "return", "throw", "switch", "where", "while",
        "Any", "as", "await", "false", "is", "nil", "self", "Self", "super", "throws", "true", "try",
    ]
}
