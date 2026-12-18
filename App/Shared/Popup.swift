import SwiftUI

/// A centered card over a dimmed page instead of a sheet from the bottom, like the web app's popups. It covers the tab
/// bar too, so nothing behind it can be tapped. Tapping the dimmed part does nothing, so nothing typed is lost; the
/// content has its own Cancel, Done or Close button.
extension View {
    func popup<Item: Identifiable, Content: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View where Item.ID: Equatable {
        // The cover fades in with the card instead of sliding up.
        transaction(value: item.wrappedValue?.id) { $0.disablesAnimations = true }
            .fullScreenCover(item: item, onDismiss: onDismiss) { value in
                PopupCard { content(value) }
                    .presentationBackground(.clear)
            }
    }
}

extension View {
    func popup<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        popup(item: Binding<PopupFlag?>(get: { isPresented.wrappedValue ? PopupFlag() : nil },
                                        set: { isPresented.wrappedValue = $0 != nil })) { _ in content() }
    }
}

private struct PopupFlag: Identifiable { let id = 0 }

/// Closes a popup without the slide of a sheet.
@MainActor func dismissPopup(_ dismiss: DismissAction) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction) { dismiss() }
}

private struct PopupCard<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.55 : 0).ignoresSafeArea()
            content
                .background(Theme.background)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.border))
                .frame(maxWidth: 560, maxHeight: 680)
                .padding(.horizontal, 16)
                .padding(.vertical, 40)
                .scaleEffect(shown ? 1 : 0.94)
                .opacity(shown ? 1 : 0)
                .accessibilityAddTraits(.isModal)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.18)) { shown = true } }
    }
}
