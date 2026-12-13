//
//  ReliefGestureSurface.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/13/26.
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

import SwiftUI

/// A clear surface that reports the movements the user makes on it. SwiftUI has no gestures for the scroll wheel, other mouse
/// buttons, or two finger drags, so it is built on the platform's views.
#if os(macOS)
struct ReliefGestureSurface: NSViewRepresentable
{
    var OnGesture: (ReliefGesture) -> Void

    func makeNSView(context: Context) -> ReliefEventView
    {
        let View = ReliefEventView()
        View.OnGesture = OnGesture
        return View
    }

    func updateNSView(_ nsView: ReliefEventView, context: Context)
    {
        nsView.OnGesture = OnGesture
    }
}
#else
struct ReliefGestureSurface: UIViewRepresentable
{
    var OnGesture: (ReliefGesture) -> Void

    func makeCoordinator() -> ReliefTouchHandler
    {
        ReliefTouchHandler()
    }

    func makeUIView(context: Context) -> UIView
    {
        let View = UIView()
        context.coordinator.Attach(to: View)
        context.coordinator.OnGesture = OnGesture
        return View
    }

    func updateUIView(_ uiView: UIView, context: Context)
    {
        context.coordinator.OnGesture = OnGesture
    }
}
#endif
