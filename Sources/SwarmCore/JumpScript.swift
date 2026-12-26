import Foundation

/// AppleScript that brings a terminal's tab with a given tty to the front.
public enum JumpScript {
    /// nil when the terminal has no script (bring the app forward instead) or the tty doesn't look like a tty.
    public static func source(bundleID: String, tty: String) -> String? {
        guard tty.range(of: #"^/dev/tty[A-Za-z0-9]+$"#, options: .regularExpression) != nil else { return nil }
        switch bundleID {
        case "com.mitchellh.ghostty":
            return """
            tell application id "com.mitchellh.ghostty"
                focus (first terminal whose tty is "\(tty)")
                activate
            end tell
            """
        case "com.apple.Terminal":
            return """
            tell application id "com.apple.Terminal"
                repeat with w in windows
                    repeat with t in tabs of w
                        if tty of t is "\(tty)" then
                            set selected of t to true
                            set index of w to 1
                            activate
                            return
                        end if
                    end repeat
                end repeat
            end tell
            """
        case "com.googlecode.iterm2":
            return """
            tell application id "com.googlecode.iterm2"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            if tty of s is "\(tty)" then
                                select w
                                select t
                                select s
                                activate
                                return
                            end if
                        end repeat
                    end repeat
                end repeat
            end tell
            """
        default:
            return nil
        }
    }
}
