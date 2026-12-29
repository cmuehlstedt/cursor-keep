import Foundation
public enum FixtureRootPolicy {
    public static func allows(_ root: String, protectedPath: String) -> Bool {
        let candidate = root.precomposedStringWithCanonicalMapping.lowercased()
        let protected = protectedPath.precomposedStringWithCanonicalMapping.lowercased()
        return !candidate.isEmpty && candidate != "/" && candidate != protected && !candidate.hasPrefix(protected + "/") && !protected.hasPrefix(candidate + "/")
    }
}
public enum FixtureArguments {
    public static func valid(_ arguments: [String]) -> Bool {
        let synthetic = Set(["--self-check","--check-existing","--root","--helper","--transfer","--launch-check","--simulate-login","--capture","--backdrop","--benchmark","--fixture-guard-check"])
        guard arguments.contains("--fixture") else { return !arguments.contains(where:synthetic.contains) }
        guard let i = arguments.firstIndex(of:"--root"), i + 1 < arguments.count else { return false }
        return arguments[i+1].hasPrefix("/")
    }
}
