import UIKit

/// The small taps in the hand. One place for all of them, so they stay consistent and one switch
/// (Settings, Look and feel) turns them all off. iOS itself stays silent when the phone's own
/// "System Haptics" setting is off.
enum Haptics {
    enum Kind: String {
        /// A like landed: the heart button, or a double tap on a photo.
        case like
        /// A like was taken back, a post was saved or unsaved: a lighter tap.
        case unlike, save
        /// A message was sent.
        case send
        /// A button of Unhooked's own bottom bar, or the point in a pull where letting go reloads.
        case select
        /// The page is being reloaded after a pull.
        case reload
        /// Sliding a message to reply: far enough to reply, and back again.
        case lock, unlock
        /// Someone is calling.
        case ring
    }

    static func play(_ kind: Kind) {
        guard RuleStore.shared.haptics else { return }
        switch kind {
        case .like:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.9)
        case .unlike, .save:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .send:
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        case .select:
            UISelectionFeedbackGenerator().selectionChanged()
        case .reload:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .lock:
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        case .unlock:
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.7)
        case .ring:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }
}
