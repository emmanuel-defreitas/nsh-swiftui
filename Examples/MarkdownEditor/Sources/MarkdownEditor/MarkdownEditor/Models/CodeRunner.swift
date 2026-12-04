import Foundation

enum CodeAction: String { case run, test }

enum CodeRunner {
    static func execute(_ action: CodeAction, language: CodeLanguage, source: String) async throws -> String {
        guard let script = Bundle.notesResources.url(forResource: "run-note", withExtension: "py") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try await Task.detached(priority: .userInitiated) {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try Data(source.utf8).write(to: file, options: .atomic)
            defer { try? FileManager.default.removeItem(at: file) }
            let input = try FileHandle(forReadingFrom: file)
            defer { try? input.close() }
            let pipe = Pipe()
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            process.arguments = ["-I", script.path, language.rawValue, action.rawValue]
            process.standardInput = input
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            let data = try pipe.fileHandleForReading.readToEnd() ?? Data()
            process.waitUntilExit()
            let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
            let result = "\(action.rawValue.capitalized) · exit \(process.terminationStatus)"
            return output.isEmpty ? result : result + "\n" + output
        }.value
    }
}
