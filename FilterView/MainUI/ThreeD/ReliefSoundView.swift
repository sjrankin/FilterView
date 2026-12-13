//
//  ReliefSoundView.swift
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

/// A still picture in 3D whose heights follow the sound, drawn many times a second.
struct ReliefSoundView: View
{
    var Picture: Image
    var SourceID: UUID
    /// The 3D filter's options, with the size to draw at.
    var Options: [String: String]?
    /// Called once the picture with these options is on screen.
    var OnRendered: () -> Void
    var OnHistogram: ((ColorHistogram?) -> Void)? = nil
    /// Draws the picture. Held by the parent, which records from it.
    var Screen: ReliefLiveScreen

    private struct Job: Equatable
    {
        var SourceID: UUID
        var Options: [String: String]?
    }

    var body: some View
    {
        ZStack
        {
            Color.black
            if Screen.IsShowing
            {
                ReliefLiveView(Screen: Screen, Serial: Screen.Serial)
            }
        }
        .task(id: Job(SourceID: SourceID, Options: Options))
        {
            await Animate()
        }
    }

    private func Animate() async
    {
        let Settings = ReliefSettings(Options: Options)
        guard let Source = ImageUtility.ImageToCGImage(Picture) else
        {
            return
        }
        do
        {
            try await Screen.Show(Source, Settings: Settings)
        }
        catch
        {
            #if DEBUG
            print("3D with sound failed: \(error)")
            #endif
            return
        }
        OnRendered()
        var Frame = 0
        while !Task.isCancelled
        {
            try? await Task.sleep(for: .milliseconds(1000 / SoundMonitor.Rate))
            await Screen.Redraw(Settings)
            FrameRateMeter.Shared.Tick()
            // The histogram does not need every frame.
            Frame += 1
            if Frame % 8 == 0,
               let OnHistogram,
               let Shown = await Screen.Picture()
            {
                OnHistogram(await Task.detached(priority: .utility) { ColorHistogram(Image: Shown) }.value)
            }
        }
    }
}
