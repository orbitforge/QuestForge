import SwiftUI

extension View {
    @ViewBuilder
    func questForgeInlineNavigationTitleDisplayMode() -> some View {
#if os(iOS)
        navigationBarTitleDisplayMode(.inline)
#else
        self
#endif
    }
}
