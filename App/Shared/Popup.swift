import SwiftUI

/// A small popup holds a short message or a few fields and is as tall as its content; a large one holds a list, a form or a
/// long text and takes most of the screen. Both have the same structure: a heading, the content, and the buttons at the bottom.
/// It is the web app's dialog (`app-dialog`): a card of 460 points (900 on the web, as wide as the phone allows here) over a
/// dimmed page, a heading, then a footer of buttons on the right.
enum PopupSize {
    case small, large
}

private struct PopupSizeKey: EnvironmentKey {
    static let defaultValue = PopupSize.large
}

extension EnvironmentValues {
    fileprivate var popupSize: PopupSize {
        get { self[PopupSizeKey.self] }
        set { self[PopupSizeKey.self] = newValue }
    }
}

/// A card over a dimmed page instead of a sheet from the bottom, like the web app's dialogs. It covers the tab bar too, so
/// nothing behind it can be tapped. A tap on the dimmed part closes it, like Cancel; a form with changes that would be lost asks
/// first (`onTapOutsidePopup`). The content has its own buttons (use `PopupFrame`).
extension View {
    func popup<Item: Identifiable, Content: View>(
        item: Binding<Item?>, size: PopupSize = .large, onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View where Item.ID: Equatable {
        // The cover fades in with the card instead of sliding up.
        transaction(value: item.wrappedValue?.id) { $0.disablesAnimations = true }
            .fullScreenCover(item: item, onDismiss: onDismiss) { value in
                PopupCard(size: size) { content(value) }
                    .presentationBackground(.clear)
            }
    }

    func popup<Content: View>(
        isPresented: Binding<Bool>, size: PopupSize = .large, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        popup(item: Binding<PopupFlag?>(get: { isPresented.wrappedValue ? PopupFlag() : nil },
                                        set: { isPresented.wrappedValue = $0 != nil }), size: size) { _ in content() }
    }

    /// A question with a button for the answer, as a small popup (instead of the system's action sheet or alert).
    func confirmPopup(
        _ title: String, message: String? = nil, isPresented: Binding<Bool>, confirmTitle: String,
        role: ButtonRole? = nil, onConfirm: @escaping () -> Void
    ) -> some View {
        popup(isPresented: isPresented, size: .small) {
            ConfirmPopupContent(title: title, message: message, confirmTitle: confirmTitle, role: role, onConfirm: onConfirm)
        }
    }
}

extension View {
    /// A message with one OK button, as a small popup (instead of the system alert).
    func noticePopup(_ title: String, message: String, isPresented: Binding<Bool>, onClose: @escaping () -> Void = {}) -> some View {
        popup(isPresented: isPresented, size: .small) {
            NoticePopupContent(title: title, message: message, onClose: onClose)
        }
    }
}

private struct NoticePopupContent: View {
    let title: String
    let message: String
    let onClose: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PopupFrame(title, message: message) {
            EmptyView()
        } footer: {
            Button("OK") {
                onClose()
                dismissPopup(dismiss)
            }
            .buttonStyle(.popupPrimary)
        }
        .onTapOutsidePopup {
            onClose()
            dismissPopup(dismiss)
        }
    }
}

/// What a tap beside the card does when the popup does not just close.
@MainActor private final class PopupCloser {
    var action: (() -> Void)?
}

private struct PopupCloserKey: EnvironmentKey {
    static let defaultValue: PopupCloser? = nil
}

extension EnvironmentValues {
    fileprivate var popupCloser: PopupCloser? {
        get { self[PopupCloserKey.self] }
        set { self[PopupCloserKey.self] = newValue }
    }
}

private struct TapOutsidePopup: ViewModifier {
    let action: () -> Void
    @Environment(\.popupCloser) private var closer

    func body(content: Content) -> some View { content.onAppear { closer?.action = action } }
}

extension View {
    /// Replaces the closing by a tap beside the card, for a popup that asks before it loses changes or that is saving.
    func onTapOutsidePopup(perform action: @escaping () -> Void) -> some View { modifier(TapOutsidePopup(action: action)) }
}

private struct PopupFlag: Identifiable { let id = 0 }

/// Closes a popup without the slide of a sheet.
@MainActor func dismissPopup(_ dismiss: DismissAction) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction) { dismiss() }
}

private struct PopupCard<Content: View>: View {
    let size: PopupSize
    @ViewBuilder let content: Content
    @State private var shown = false
    @State private var closer = PopupCloser()
    @Environment(\.dismiss) private var dismiss

    private func close() {
        if let action = closer.action { action() } else { dismissPopup(dismiss) }
    }

    var body: some View {
        ZStack {
            Theme.scrim.opacity(shown ? 1 : 0).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            content
                .environment(\.popupSize, size)
                .environment(\.popupCloser, closer)
                .background(Theme.panel)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous).stroke(Theme.border))
                .frame(maxWidth: size == .small ? 460 : 560, maxHeight: size == .small ? 520 : 680)
                .fixedSize(horizontal: false, vertical: size == .small)
                .padding(.horizontal, 16)
                .padding(.vertical, 40)
                .scaleEffect(shown ? 1 : 0.94)
                .opacity(shown ? 1 : 0)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape, close)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.18)) { shown = true } }
    }
}

/// The structure of every popup: a heading, an optional line under it, the content, and the buttons on the right.
struct PopupFrame<Content: View, Footer: View>: View {
    @Environment(\.popupSize) private var size
    let title: String
    var message: String?
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    init(_ title: String, message: String? = nil, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.message = message
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            if let message { Text(message).font(.footnote).foregroundStyle(Theme.muted) }
            if size == .large {
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                content.frame(maxWidth: .infinity, alignment: .topLeading)
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                footer
            }
        }
        .padding(22)
        .frame(maxHeight: size == .large ? .infinity : nil)
    }
}

/// The two looks of a popup button, as on the web: the grey secondary button and the solid blue primary one; a destructive
/// action has the grey look with red text.
struct PopupButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive }
    let kind: Kind
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(kind == .primary ? Color.white : (kind == .destructive ? Theme.negative : Theme.text))
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(kind == .primary ? Theme.primarySolid : Theme.buttonFill)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(kind == .primary ? Theme.primarySolid : Theme.buttonBorder))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
    }
}

extension ButtonStyle where Self == PopupButtonStyle {
    static var popupPrimary: PopupButtonStyle { PopupButtonStyle(kind: .primary) }
    static var popupSecondary: PopupButtonStyle { PopupButtonStyle(kind: .secondary) }
    static var popupDestructive: PopupButtonStyle { PopupButtonStyle(kind: .destructive) }
}

private struct ConfirmPopupContent: View {
    let title: String
    let message: String?
    let confirmTitle: String
    let role: ButtonRole?
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PopupFrame(title, message: message) {
            EmptyView()
        } footer: {
            Button("Cancel") { dismissPopup(dismiss) }.buttonStyle(.popupSecondary)
            Button(confirmTitle) {
                // The answer first: closing the popup clears what the caller asked about.
                onConfirm()
                dismissPopup(dismiss)
            }
            .buttonStyle(role == .destructive ? .popupDestructive : .popupPrimary)
        }
    }
}
