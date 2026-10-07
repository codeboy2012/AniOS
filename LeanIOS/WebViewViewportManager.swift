//
//  WebViewViewportManager.swift
//  MedianIOS
//
//  Created by Kevz on 1/16/26.
//  Copyright © 2026 GoNative.io LLC. All rights reserved.
//

import GoNativeCore
import WebKit

@objc final class WebViewViewportManager: NSObject {
    @objc static let shared = WebViewViewportManager()
    
    var currentUserScript: WKUserScript?
    
    @objc func handleUrl(_ url: URL, query: [AnyHashable: Any], webView: WKWebView?, completion: @escaping ([AnyHashable : Any]) -> Void) {
        if url.path.hasPrefix("/getZoom") {
            getViewportScale(webView: webView, completion: completion)
        } else if url.path == "/setZoom" {
            if let zoom = query["zoom"] as? NSNumber {
                setViewport(scale: zoom, width: nil, webView: webView)
                completion(["success": true])
            } else {
                completion(["success": false, "error": "Invalid zoom value"])
            }
        }
    }

    @objc func getViewportScale(webView: WKWebView?, completion: @escaping ([AnyHashable : Any]) -> Void) {
        let javascript =
        """
            (function() {
                var meta = document.querySelector('meta[name=viewport]');
                if (!meta) return null;
                var content = meta.getAttribute('content');
                if (!content) return null;
                var match = content.match(/initial-scale\\s*=\\s*([0-9\\.]+)/);
                return match ? parseFloat(match[1]) : null;
            })();
        """
        
        webView?.evaluateJavaScript(javascript) { result, error in
            guard error == nil, let value = result as? NSNumber else {
                completion(["zoom": 1])
                return
            }
            completion(["zoom": CGFloat(truncating: value)])
        }
    }

    /// Rewrites the page's viewport meta using MERGE semantics.
    ///
    /// Safe-area architecture contract: the native shell is full-bleed (the
    /// WKWebView frame extends under the status bar / Dynamic Island), so the
    /// page MUST be allowed to lay out into that region — i.e. the site's
    /// `viewport-fit=cover` declaration must survive every page load. The
    /// historical implementation REPLACED the meta content with
    /// "width=<screen/zoom>,initial-scale=…,user-scalable=no", which dropped
    /// `viewport-fit=cover` (and `interactive-widget`), zeroed
    /// env(safe-area-inset-*) for the page and produced a background-colored
    /// "fake" top bar below the Dynamic Island. This implementation preserves
    /// every site-declared directive and only overrides what the app actually
    /// requests (initial-scale / width / user-scalable).
    @objc func setViewport(scale: NSNumber?, width: NSNumber?, webView: WKWebView?) {
        var scaleContent = ""
        var widthContent = ""
        
        if let scale = scale, scale.doubleValue > 0 {
            let initialScale = String(format: "%.3f", scale.doubleValue)
            scaleContent = String(format: "initial-scale=%@", initialScale)
        } else if let width = width {
            widthContent = String(format: "width=%@", width)
        }
        
        let userScalable = GoNativeAppConfig.shared()!.pinchToZoom ? "yes" : "no"
        
        let javascript =
        """
            (function() {
                var meta = document.querySelector('meta[name=viewport]');
                var props = {};
                var order = [];
                var add = function(k, v) {
                    k = String(k).trim().toLowerCase();
                    if (!k) return;
                    if (!(k in props)) order.push(k);
                    props[k] = String(v).trim();
                };
                var has = function(k) { return Object.prototype.hasOwnProperty.call(props, k); };
                if (!meta) {
                    meta = document.createElement('meta');
                    meta.name = 'viewport';
                    (document.head || document.documentElement).appendChild(meta);
                    // Synthetic default for pages without any viewport meta.
                    // The shell is full-bleed, so cover keeps env(safe-area-inset-*)
                    // meaningful; pages that declare their own meta keep full control.
                    add('width', 'device-width');
                    add('initial-scale', '1');
                    add('viewport-fit', 'cover');
                } else {
                    var existing = meta.getAttribute('content') || '';
                    var parts = existing.split(',');
                    for (var i = 0; i < parts.length; i++) {
                        var part = parts[i];
                        var eq = part.indexOf('=');
                        if (eq < 0) { add(part, ''); } else { add(part.slice(0, eq), part.slice(eq + 1)); }
                    }
                }
                // App-requested overrides only; everything the site declared
                // (width=device-width, viewport-fit=cover, interactive-widget,
                // ...) is preserved.
                var scaleOverride = '\(scaleContent)';
                if (scaleOverride) {
                    var eq1 = scaleOverride.indexOf('=');
                    add(scaleOverride.slice(0, eq1), scaleOverride.slice(eq1 + 1));
                }
                var widthOverride = '\(widthContent)';
                if (widthOverride) {
                    var eq2 = widthOverride.indexOf('=');
                    add(widthOverride.slice(0, eq2), widthOverride.slice(eq2 + 1));
                }
                add('user-scalable', '\(userScalable)');
                var out = [];
                for (var j = 0; j < order.length; j++) {
                    var k2 = order[j];
                    out.push(props[k2] === '' ? k2 : k2 + '=' + props[k2]);
                }
                meta.setAttribute('content', out.join(','));
            })();
        """
        
        updateCurrentScript(javascript, webView: webView)
    }
    
    private func updateCurrentScript(_ javascript: String, webView: WKWebView?) {
        guard let webView = webView else {
            return
        }
        
        webView.evaluateJavaScript(javascript, completionHandler: nil)
        
        let newScript = WKUserScript(source: javascript, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        var userScripts = webView.configuration.userContentController.userScripts
        
        if let currentUserScript = currentUserScript {
            userScripts.removeAll(where: { $0 == currentUserScript } )
            webView.configuration.userContentController.removeAllUserScripts()
            
            for userScript in userScripts {
                webView.configuration.userContentController.addUserScript(userScript)
            }
        }
        
        webView.configuration.userContentController.addUserScript(newScript)
        currentUserScript = newScript
    }
}
