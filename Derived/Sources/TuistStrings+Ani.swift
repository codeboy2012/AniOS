// swiftlint:disable:this file_name
// swiftlint:disable all
// swift-format-ignore-file
// swiftformat:disable all
// Generated using tuist — https://github.com/tuist/tuist

import Foundation

// swiftlint:disable superfluous_disable_command file_length implicit_return

// MARK: - Strings

// swiftlint:disable explicit_type_interface function_parameter_count identifier_name line_length
// swiftlint:disable nesting type_body_length type_name
public enum AniStrings: Sendable {
  public enum InfoPlist {
  }
  public enum Localizable {
  /// Cancel
    public static let buttonCancel = AniStrings.tr("Localizable", "button-cancel")
    /// Copy link address
    public static let buttonCopyLink = AniStrings.tr("Localizable", "button-copy-link")
    /// Done
    public static let buttonDone = AniStrings.tr("Localizable", "button-done")
    /// Menu
    public static let buttonMenu = AniStrings.tr("Localizable", "button-menu")
    /// OK
    public static let buttonOk = AniStrings.tr("Localizable", "button-ok")
    /// Open link in external browser
    public static let buttonOpenExternal = AniStrings.tr("Localizable", "button-open-external")
    /// Share link
    public static let buttonShareLink = AniStrings.tr("Localizable", "button-share-link")
    /// View
    public static let buttonView = AniStrings.tr("Localizable", "button-view")
  }
}
// swiftlint:enable explicit_type_interface function_parameter_count identifier_name line_length
// swiftlint:enable nesting type_body_length type_name

// MARK: - Implementation Details

extension AniStrings {
  private static func tr(_ table: String, _ key: String, _ args: CVarArg...) -> String {
    let format = Bundle.module.localizedString(forKey: key, value: nil, table: table)
    return String(format: format, locale: Locale.current, arguments: args)
  }
}

// swiftlint:disable convenience_type
// swiftformat:enable all
// swiftlint:enable all
