//
//  ReliefLiveScreen.swift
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

import Foundation
import CoreGraphics
import Metal
import Observation

/// The 3D picture of live video. Frames are drawn into textures that the screen shows directly, so they are not copied back from
/// the GPU unless something needs the pixels. The last frame's cells are kept, so that moving the camera redraws at once instead
/// of waiting for the next frame.
@Observable @MainActor
final class ReliefLiveScreen
{
    /// True while this is what shows the live video.
    private(set) var IsShowing = false
    /// Changes each time there is a new picture.
    private(set) var Serial = 0
    /// The newest picture.
    @ObservationIgnored private(set) var Texture: MTLTexture? = nil

    @ObservationIgnored private var Targets: ReliefTargets? = nil
    @ObservationIgnored private var Next = 0
    @ObservationIgnored private var Scene: ReliefScene? = nil
    /// Settings waiting to be redrawn with.
    @ObservationIgnored private var Wanted: ReliefSettings? = nil
    @ObservationIgnored private var Redrawing = false

    /// Draws a new frame.
    func Show(_ Frame: CGImage, Settings: ReliefSettings) async throws
    {
        let Made = try await MetalProcessor.Shared.PrepareRelief(Frame, Columns: Settings.Columns)
        Scene = Made
        try await Draw(Made, Settings: Settings)
    }

    /// Draws the last frame again, with the camera or other settings changed. Calls made while one is drawing are combined.
    func Redraw(_ Settings: ReliefSettings) async
    {
        Wanted = Settings
        guard !Redrawing else
        {
            return
        }
        Redrawing = true
        defer
        {
            Redrawing = false
        }
        while let Latest = Wanted
        {
            Wanted = nil
            // A different number of columns needs the frame reduced again, which the next frame does.
            guard let Scene,
                  Scene.Grid == ReliefGrid(Columns: Latest.Columns, Width: Scene.Width, Height: Scene.Height) else
            {
                continue
            }
            try? await Draw(Scene, Settings: Latest)
        }
    }

    /// Copies the newest picture from the GPU. `nil` if there is none.
    func Picture() async -> CGImage?
    {
        guard let Texture else
        {
            return nil
        }
        return try? await MetalProcessor.Shared.MakeImage(From: Texture, Opaque: true)
    }

    /// Forgets the picture, when live video is shown another way or stops.
    func Clear()
    {
        IsShowing = false
        Texture = nil
        Scene = nil
        Targets = nil
        Wanted = nil
    }

    private func Draw(_ Scene: ReliefScene, Settings: ReliefSettings) async throws
    {
        let Viewport = Settings.Viewport?.Limited(To: ReliefViewportSize.LongestLive)
        let Width = Viewport?.Width ?? Scene.Width
        let Height = Viewport?.Height ?? Scene.Height
        if Targets?.Width != Width || Targets?.Height != Height
        {
            Targets = try await MetalProcessor.Shared.MakeReliefTargets(Width: Width, Height: Height, Outputs: 3)
        }
        guard let Targets else
        {
            return
        }
        Next = (Next + 1) % Targets.Outputs.count
        let Output = Targets.Outputs[Next]
        try await MetalProcessor.Shared.DrawRelief(Scene, Settings: Settings, Targets: Targets, Output: Output)
        // Cleared while drawing.
        guard self.Scene != nil else
        {
            return
        }
        Texture = Output
        IsShowing = true
        Serial += 1
    }
}
