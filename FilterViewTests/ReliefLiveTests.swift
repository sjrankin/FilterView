//
//  ReliefLiveTests.swift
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

import Testing
import Foundation
import CoreGraphics
@testable import FilterView

struct ReliefLiveTests
{
    @Test func PicturesAreFittedAndCentered()
    {
        let Wide = CGRect.AspectFit(CGSize(width: 200, height: 100), Inside: CGSize(width: 100, height: 100))
        #expect(Wide == CGRect(x: 0, y: 25, width: 100, height: 50))
        let Tall = CGRect.AspectFit(CGSize(width: 100, height: 200), Inside: CGSize(width: 400, height: 100))
        #expect(Tall == CGRect(x: 175, y: 0, width: 50, height: 100))
        #expect(CGRect.AspectFit(.zero, Inside: CGSize(width: 10, height: 10)) == .zero)
    }

    @Test func ViewportsAreEvenAndLimited() throws
    {
        let Area = try #require(ReliefViewportSize(Points: CGSize(width: 700.5, height: 410), Scale: 2))
        #expect(Area.Width == 1400 && Area.Height == 820)
        #expect(ReliefViewportSize(Text: Area.Text) == Area)
        let Small = Area.Limited(To: 700)
        #expect(Small.Width == 700 && Small.Height == 410)
        #expect(Area.Limited(To: 4000) == Area)
        #expect(ReliefViewportSize(Points: .zero, Scale: 2) == nil && ReliefViewportSize(Text: "") == nil)
    }

    /// A tall picture shown in a wide space is drawn wide, and its saved camera options are left as they were.
    @Test @MainActor func A3DViewFillsItsSpaceWhateverThePicturesShape() async throws
    {
        let Picture = try #require(CGImage.DemoPattern(Width: 90, Height: 160))
        let Wide = try #require(ReliefViewportSize(Width: 320, Height: 180))
        let Selection = FilterSelection(Filter: Grid3D.FilterName, Options: [:], DisplayName: "3D Grid", Parameters: [])
        let Filled = Selection.Filling(Wide)
        #expect(ReliefSettings(Options: Filled.Options).Viewport == Wide)
        let Drawn = try await Grid3D().ProcessImage(Picture, Filled.Options)
        #expect(Drawn.width == 320 && Drawn.height == 180)
        let Plain = try await Grid3D().ProcessImage(Picture, Selection.Options)
        #expect(Plain.width == 90 && Plain.height == 160)

        let Screen = ReliefLiveScreen()
        try await Screen.Show(Picture, Settings: ReliefSettings(Options: Filled.Options))
        let Live = try #require(await Screen.Picture())
        #expect(Live.width == 320 && Live.height == 180)
    }

    @Test @MainActor func TheLiveScreenDrawsWhatAStillRenderDoes() async throws
    {
        let Frame = try #require(CGImage.DemoPattern(Width: 320, Height: 180))
        let Screen = ReliefLiveScreen()
        #expect(!Screen.IsShowing)
        let First = ReliefSettings(Options: ["SHAPE": "Blocks"])
        // More frames than there are textures to draw into.
        for _ in 0 ..< 5
        {
            try await Screen.Show(Frame, Settings: First)
        }
        #expect(Screen.IsShowing && Screen.Serial == 5)
        try await Compare(Screen, Frame, First)

        // Turning the camera redraws the frame it has.
        let Turned = ReliefSettings(Options: ["SHAPE": "Blocks", "YAW": "40", "PITCH": "-20"])
        await Screen.Redraw(Turned)
        #expect(Screen.Serial == 6)
        try await Compare(Screen, Frame, Turned)

        // A different grid waits for the next frame.
        await Screen.Redraw(ReliefSettings(Options: ["COLUMNS": "24"]))
        #expect(Screen.Serial == 6)

        Screen.Clear()
        #expect(!Screen.IsShowing)
        #expect(await Screen.Picture() == nil)
    }

    @MainActor private func Compare(_ Screen: ReliefLiveScreen, _ Frame: CGImage, _ Settings: ReliefSettings) async throws
    {
        let Shown = try #require(await Screen.Picture())
        let Still = try await MetalProcessor.Shared.RenderRelief(Frame, Settings: Settings)
        #expect(PixelBuffer.Bytes(Shown, Width: 320, Height: 180) == PixelBuffer.Bytes(Still, Width: 320, Height: 180))
    }
}
