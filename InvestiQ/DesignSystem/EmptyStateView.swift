import SwiftUI

/// Empty state (docs/UI_UX.md §5): icon, title, explanation and an optional action, centred in the space
/// the missing content would fill.
///
/// Use it instead of `ContentUnavailableView` directly. That view is only as wide as its text, so in the
/// leading-aligned stacks screens and cards use it sat at their left edge (first manual test on a Mac).
/// `fillsHeight` is for an empty state that is the only content below a toolbar: without it the stack is
/// shorter than the pane and the toolbar slides down to the middle of the window.
struct EmptyStateView<Actions: View>: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    private let description: Text?
    private let fillsHeight: Bool
    private let actions: Actions

    init(_ title: LocalizedStringKey, systemImage: String, description: Text? = nil, fillsHeight: Bool = false,
         @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.systemImage = systemImage
        self.description = description
        self.fillsHeight = fillsHeight
        self.actions = actions()
    }

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            if let description { description }
        } actions: {
            actions
        }
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil)
    }
}

extension EmptyStateView where Actions == EmptyView {
    init(_ title: LocalizedStringKey, systemImage: String, description: Text? = nil, fillsHeight: Bool = false) {
        self.init(title, systemImage: systemImage, description: description, fillsHeight: fillsHeight) { EmptyView() }
    }
}
