import SwiftUI

#if os(macOS)
import AppKit
public typealias AniImage = NSImage
#else
import UIKit
public typealias AniImage = UIImage
#endif

/// The image type the shared layers store, so artwork code compiles on every
/// Apple platform without `#if` at the call site.
extension Image {
    init(aniImage: AniImage) {
        #if os(macOS)
        self.init(nsImage: aniImage)
        #else
        self.init(uiImage: aniImage)
        #endif
    }
}

enum AniPlatform {
    /// Opens a URL in the user's browser, never inside the app.
    static func openExternal(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }

    static var userAgent: String {
        #if os(macOS)
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "AniOS/1.0 (macOS \(version.majorVersion).\(version.minorVersion))"
        #else
        return "AniOS/1.0 (iOS)"
        #endif
    }

    static var isMac: Bool {
        #if os(macOS)
        return true
        #else
        return false
        #endif
    }

    /// Keeps the display awake during playback, as Ani.pm's documented
    /// `screen-wake-lock` does inside the frame. A no-op on the Mac, where the
    /// system owns display sleep.
    static func setScreenAwake(_ awake: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = awake
        #endif
    }

    /// Speaks a short state change for VoiceOver when the viewer asked for it.
    static func announce(_ message: String) {
        #if os(iOS)
        UIAccessibility.post(notification: .announcement, argument: message)
        #endif
    }
}

enum AniSearchField {
    static var placement: SearchFieldPlacement {
        #if os(iOS)
        return .navigationBarDrawer(displayMode: .always)
        #else
        return .automatic
        #endif
    }
}

/// Toolbar placements that differ between the two toolbars.
enum AniToolbarPlacement {
    static var trailing: ToolbarItemPlacement {
        #if os(iOS)
        return .topBarTrailing
        #else
        return .primaryAction
        #endif
    }
}

/// Whether the current shell already provides the iPad-style section bar. The
/// compact navigation chrome only applies when it does not.
struct AniUsesSectionBarKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var aniUsesSectionBar: Bool {
        get { self[AniUsesSectionBarKey.self] }
        set { self[AniUsesSectionBarKey.self] = newValue }
    }
}

/// Removes the compact navigation bar's own background and replaces it with the
/// shared vertical fade. iPad and Mac keep their floating section bar, so this
/// is a no-op wherever that shell is used.
struct AniCompactNavigationChrome: ViewModifier {
    @Environment(\.aniUsesSectionBar) private var usesSectionBar
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if usesSectionBar {
            content
        } else {
            content
                .aniHiddenBarBackground(.navigationBar)
                .toolbarColorScheme(colorScheme, for: .navigationBar)
                .overlay(alignment: .top) { AniTopNavigationFade() }
        }
        #else
        content
        #endif
    }
}

extension View {
    /// `.navigationBarTitleDisplayMode` has no macOS equivalent; the window
    /// title bar already behaves the way `.inline` asks the iOS bar to.
    @ViewBuilder
    func aniInlineTitle() -> some View {
        #if os(iOS)
        self
            .navigationBarTitleDisplayMode(.inline)
            .modifier(AniCompactNavigationChrome())
        #else
        self
        #endif
    }

    /// Hides the system tab bar where the solid capsule fallback is used, and
    /// leaves it entirely alone on iOS 26 so its native Liquid Glass treatment
    /// is preserved.
    @ViewBuilder
    func aniPhoneTabBar(hidden: Bool) -> some View {
        #if os(iOS)
        if hidden {
            if #available(iOS 18.0, *) {
                self.toolbarVisibility(.hidden, for: .tabBar)
            } else {
                self.toolbar(.hidden, for: .tabBar)
            }
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// Hides a system bar's own container surface. `toolbarBackground` is
    /// deprecated as of iOS 26; the newer visibility API is the one the
    /// floating Liquid Glass tab bar honours.
    @ViewBuilder
    func aniHiddenBarBackground(_ placement: ToolbarPlacement) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *) {
            self.toolbarBackgroundVisibility(.hidden, for: placement)
        } else {
            self.toolbarBackground(.hidden, for: placement)
        }
        #else
        self
        #endif
    }

    /// A full-screen player on iOS is a modal sheet on the Mac, where a
    /// full-screen cover would fight the window.
    @ViewBuilder
    func aniPlayerCover<Item: Identifiable, Content: View>(item: Binding<Item?>,
                                                           @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        #if os(iOS)
        fullScreenCover(item: item, content: content)
        #else
        // A Mac sheet sizes itself to its content, so give the player the
        // largest panel the window comfortably allows; otherwise it would open
        // as a small floating card unlike the iPad's full-screen stage.
        sheet(item: item) { value in
            content(value)
                .frame(minWidth: 900, minHeight: 560)
        }
        #endif
    }

    /// Keeps a resized Mac window above the width where the section bar and
    /// grids still read naturally. iPad and iPhone layout is unchanged.
    @ViewBuilder
    func aniDesktopWindowMinimum() -> some View {
        #if os(macOS)
        self.frame(minWidth: 780, minHeight: 560)
        #else
        self
        #endif
    }

    /// Caps a full-bleed control that would look stretched across a wide Mac
    /// window. The same control stays full width on iPad.
    @ViewBuilder
    func aniDesktopControlWidth(_ width: CGFloat = 760) -> some View {
        #if os(macOS)
        // Cap the control, then claim the window's full width so the scroll
        // view and the results below it never shrink to the control's width.
        self
            .frame(maxWidth: width, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        #else
        self
        #endif
    }

    /// Hides system chrome where the platform has it. A no-op on Mac, which
    /// keeps its window chrome.
    func aniImmersiveChrome() -> some View {
        #if os(iOS)
        return self
            .statusBarHidden(true)
            .persistentSystemOverlays(.hidden)
        #else
        return self
        #endif
    }
}
