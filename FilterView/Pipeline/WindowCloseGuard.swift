//
//  WindowCloseGuard.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 11/27/26.
//
//  Copyright 2026 Stuart Rankin
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

#if os(macOS)
import SwiftUI
import AppKit

/// Lets a SwiftUI window say no to being closed by its close button or ⌘W, which SwiftUI has no way to do, and shows the dot in the
/// close button that marks unsaved changes. Put it in the window's background.
///
/// AppKit is used only for this: the window's delegate is wrapped so `windowShouldClose` asks `ShouldClose` first; everything
/// else still goes to SwiftUI's own delegate.
struct WindowCloseGuard: NSViewRepresentable
{
    /// True if the window has unsaved changes (shown as a dot in its close button).
    var IsEdited: Bool
    /// Asked when the user tries to close the window. Returns false to keep it open.
    var ShouldClose: () -> Bool

    func makeNSView(context: Context) -> GuardView
    {
        GuardView()
    }

    func updateNSView(_ View: GuardView, context: Context)
    {
        View.Proxy.ShouldClose = ShouldClose
        View.IsEdited = IsEdited
        View.Install()
    }

    /// An empty view that finds its window and wraps the window's delegate.
    final class GuardView: NSView
    {
        let Proxy = CloseProxy()
        var IsEdited = false

        override func viewDidMoveToWindow()
        {
            super.viewDidMoveToWindow()
            Install()
        }

        /// Wraps the window's delegate (again, if SwiftUI has replaced it) and updates the unsaved-changes dot.
        func Install()
        {
            guard let Window = window else
            {
                return
            }
            if Window.delegate !== Proxy
            {
                Proxy.Original = Window.delegate
                Window.delegate = Proxy
            }
            Window.isDocumentEdited = IsEdited
        }
    }

    /// Stands in for the window's delegate: it answers `windowShouldClose` and hands every other message to the original.
    final class CloseProxy: NSObject, NSWindowDelegate
    {
        weak var Original: NSWindowDelegate?
        var ShouldClose: () -> Bool = { true }

        func windowShouldClose(_ Sender: NSWindow) -> Bool
        {
            guard ShouldClose() else
            {
                return false
            }
            return Original?.windowShouldClose?(Sender) ?? true
        }

        override func responds(to Selector: Selector!) -> Bool
        {
            super.responds(to: Selector) || (Original?.responds(to: Selector) ?? false)
        }

        override func forwardingTarget(for Selector: Selector!) -> Any?
        {
            (Original?.responds(to: Selector) ?? false) ? Original : nil
        }
    }
}
#endif
