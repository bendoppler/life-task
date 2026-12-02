/// One `modules:` item of modules.yml.
public struct ModuleEntry: Equatable, Sendable {
    public var protocolName: String
    public var module: String
    public var package: String
    public var protocolPackage: String
    /// 1-based line of the item's first line (`  - …`). Used for renderer errors; ignored by `==`.
    public var line: Int

    public init(protocolName: String, module: String, package: String, protocolPackage: String, line: Int) {
        self.protocolName = protocolName
        self.module = module
        self.package = package
        self.protocolPackage = protocolPackage
        self.line = line
    }

    public static func == (lhs: ModuleEntry, rhs: ModuleEntry) -> Bool {
        lhs.protocolName == rhs.protocolName
            && lhs.module == rhs.module
            && lhs.package == rhs.package
            && lhs.protocolPackage == rhs.protocolPackage
    }
}

public struct Manifest: Equatable, Sendable {
    public var modules: [ModuleEntry]
    public var sessions: [String]

    public init(modules: [ModuleEntry], sessions: [String]) {
        self.modules = modules
        self.sessions = sessions
    }
}

public struct CodegenError: Error, Equatable, Sendable {
    public var line: Int
    public var message: String

    public init(line: Int, message: String) {
        self.line = line
        self.message = message
    }
}
