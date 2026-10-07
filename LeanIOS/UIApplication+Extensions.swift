//
//  UIApplication+Extensions.swift
//  GonativeIO
//
//  Created by bld on 8/24/23.
//  Copyright © 2023 GoNative.io LLC. All rights reserved.
//

import UIKit

extension UIApplication {
    @objc public var currentKeyWindow: UIWindow? {
        // Scene-based lookup (UIApplication.windows is deprecated and is
        // incorrect in multi-scene iPadOS setups). This app uses a single
        // scene, but the lookup stays correct if that ever changes.
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        return scene?.keyWindow ?? scene?.windows.last { $0.isKeyWindow }
    }

    @objc public var currentStatusBarFrame: CGRect {
        return currentKeyWindow?.windowScene?.statusBarManager?.statusBarFrame ?? CGRect()
    }

    @objc public var isInterfaceOrientationPortrait: Bool {
        let interfaceOrientation = currentKeyWindow?.windowScene?.interfaceOrientation
        return interfaceOrientation != nil && interfaceOrientation!.isPortrait
    }
}
