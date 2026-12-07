import WebKit

/// Turns the rules that are switched on into the script handed to every page before it draws.
enum Injector {
    static func userScripts(for rules: ActiveRules) -> [WKUserScript] {
        // Bare mode: nothing is injected at all.
        if RuleStore.shared.bareMode { return [] }
        var payload = "{\"home\":\"/\",\"hide\":[],\"pages\":[],\"hideFixedWithText\":[],\"hideArticlesWithText\":[],\"blockPaths\":[\"^/reels(/|$)\"],\"dmReels\":\"one\",\"greyscale\":false}"
        if let data = try? JSONEncoder().encode(rules),
           let json = String(data: data, encoding: .utf8) {
            payload = json
        }
        let source = GuardScript.source.replacingOccurrences(of: "__UNHOOKED_RULES__", with: payload)
        return [WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)]
    }
}
