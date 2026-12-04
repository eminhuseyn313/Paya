import SwiftUI

// `Text(someString)` is verbatim in SwiftUI, so any title/label stored in a
// String property stays English after the user switches the in-app language.
// This shadows that initializer so those strings are looked up in the String
// Catalog using the environment locale (unknown strings — user text, food
// names — fall through unchanged).
extension Text {
    init<S: StringProtocol>(_ content: S) {
        self.init(LocalizedStringKey(String(content)))
    }
}
