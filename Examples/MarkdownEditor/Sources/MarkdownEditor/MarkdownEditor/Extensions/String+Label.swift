import Foundation

extension Bundle {
    static var notesResources: Bundle {
        #if SWIFT_PACKAGE
        .module
        #else
        .main
        #endif
    }
}

private let labels: [String: String] = {
    guard let url = Bundle.notesResources.url(forResource: "Labels", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let strings = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
    return strings
}()

func label(_ key: String) -> String { labels[key] ?? key }
