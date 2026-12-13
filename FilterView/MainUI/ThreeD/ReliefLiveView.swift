//
//  ReliefLiveView.swift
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
import MetalKit

#if os(macOS)
/// The live 3D picture.
struct ReliefLiveView: NSViewRepresentable
{
    var Screen: ReliefLiveScreen
    /// Changes with each new picture, which redraws the view.
    var Serial: Int

    func makeCoordinator() -> ReliefLiveRenderer
    {
        ReliefLiveRenderer(Screen: Screen)
    }

    func makeNSView(context: Context) -> MTKView
    {
        let View = MTKView()
        context.coordinator.Configure(View)
        return View
    }

    func updateNSView(_ View: MTKView, context: Context)
    {
        View.needsDisplay = true
    }
}
#else
/// The live 3D picture.
struct ReliefLiveView: UIViewRepresentable
{
    var Screen: ReliefLiveScreen
    /// Changes with each new picture, which redraws the view.
    var Serial: Int

    func makeCoordinator() -> ReliefLiveRenderer
    {
        ReliefLiveRenderer(Screen: Screen)
    }

    func makeUIView(context: Context) -> MTKView
    {
        let View = MTKView()
        context.coordinator.Configure(View)
        return View
    }

    func updateUIView(_ View: MTKView, context: Context)
    {
        View.setNeedsDisplay()
    }
}
#endif
