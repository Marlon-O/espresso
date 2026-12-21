import Foundation

public enum ProcessNames {
    /// The names a process can be matched by: its file name, and the name it
    /// was started as. They differ when a command is a link to a versioned file.
    public static func names(executable: String?, argv0: String?) -> Set<String> {
        var names: Set<String> = []
        for path in [executable, argv0].compactMap({ $0 }) {
            var name = (path as NSString).lastPathComponent
            if name.hasPrefix("-") { name.removeFirst() } // login shells
            if !name.isEmpty { names.insert(name) }
        }
        return names
    }
}
