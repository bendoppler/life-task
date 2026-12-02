import Foundation
import ModuleCodegenCore

// Usage: generate-modules <input.yml> <output.swift>
let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: generate-modules <input.yml> <output.swift>\n".utf8))
    exit(2)
}
let input = URL(fileURLWithPath: arguments[1])
let output = URL(fileURLWithPath: arguments[2])

do {
    let text: String
    do {
        text = try String(contentsOf: input, encoding: .utf8)
    } catch {
        throw CodegenError(line: 0, message: "cannot read \(arguments[1])")
    }
    let source = try Renderer.render(ManifestParser.parse(text))
    try source.write(to: output, atomically: true, encoding: .utf8)
} catch let error as CodegenError {
    FileHandle.standardError.write(Data("\(input.lastPathComponent):\(error.line): error: \(error.message)\n".utf8))
    exit(1)
} catch {
    FileHandle.standardError.write(Data("\(input.lastPathComponent):0: error: \(error.localizedDescription)\n".utf8))
    exit(1)
}
