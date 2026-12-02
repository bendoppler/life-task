import Testing
@testable import ModuleCodegenCore

@Suite struct PropertyNameTests {
    @Test(arguments: [
        ("VaultModule", "vault"),
        ("Vault", "vault"),
        ("Module", "module"),
        ("URLSessionModule", "urlSession"),
        ("URLSession", "urlSession"),
        ("URLModule", "url"),
        ("URL", "url"),
        ("A", "a"),
        ("AB", "ab"),
        ("ABc", "aBc"),
        ("HTTP2Module", "http2"),
        ("NotesAPIModule", "notesAPI"),
        ("already", "already"),
        ("_Private", "_Private"),
    ])
    func derivesLowerCamelCase(name: String, expected: String) {
        #expect(PropertyName.make(fromModule: name) == expected)
    }

    @Test(arguments: [
        ("DefaultModule", "`default`"),
        ("Class", "`class`"),
        ("StructModule", "`struct`"),
        ("InModule", "`in`"),
        ("Self", "`self`"),
    ])
    func escapesKeywords(name: String, expected: String) {
        #expect(PropertyName.make(fromModule: name) == expected)
    }
}
