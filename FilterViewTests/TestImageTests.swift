//
//  TestImageTests.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/14/26.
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

struct TestImageTests
{
    /// The red, green and blue bytes of one pixel. Row 0 is the top.
    private func Pixel(_ Picture: CGImage, _ X: Int, _ Y: Int) throws -> [UInt8]
    {
        let Contents = try #require(Picture.dataProvider?.data as Data?)
        let Start = Y * Picture.bytesPerRow + X * 4
        return Array(Contents[Start ..< Start + 3])
    }

    @Test func EveryTestImageIsDrawnAtTheSizeAskedFor() throws
    {
        for Test in TestImage.allCases
        {
            let Picture = try #require(Test.Picture(Width: 64, Height: 36))
            #expect(Picture.width == 64 && Picture.height == 36)
        }
    }

    @Test func HueRunsFromRedThroughGreenAndBlueBackToRed() throws
    {
        let Picture = try #require(TestImage.HueProgression.Picture(Width: 301, Height: 4))
        #expect(try Pixel(Picture, 0, 0) == [255, 0, 0])
        #expect(try Pixel(Picture, 100, 0) == [0, 255, 0])
        #expect(try Pixel(Picture, 200, 3) == [0, 0, 255])
        #expect(try Pixel(Picture, 300, 3) == [255, 0, 0])
    }

    @Test func BrightnessFallsToBlackDownThePicture() throws
    {
        let Picture = try #require(TestImage.HueAndBrightness.Picture(Width: 301, Height: 101))
        #expect(try Pixel(Picture, 100, 0) == [0, 255, 0])
        #expect(try Pixel(Picture, 100, 50) == [0, 128, 0])
        #expect(try Pixel(Picture, 100, 100) == [0, 0, 0])
    }

    @Test func SaturationFallsToWhiteDownThePicture() throws
    {
        let Picture = try #require(TestImage.HueAndSaturation.Picture(Width: 301, Height: 101))
        #expect(try Pixel(Picture, 200, 0) == [0, 0, 255])
        #expect(try Pixel(Picture, 200, 100) == [255, 255, 255])
    }

    @Test func ChosenTestImageIsRemembered() throws
    {
        let Name = "TestImageTests.\(UUID().uuidString)"
        let Defaults = try #require(UserDefaults(suiteName: Name))
        defer
        {
            Defaults.removePersistentDomain(forName: Name)
        }
        let Store = LastSourceStore(Defaults: Defaults)
        Store.Save(Test: .HueAndBrightness)
        #expect(Store.Load() == .Test(.HueAndBrightness))
        Store.SaveDemoPattern()
        #expect(Store.Load() == .DemoPattern)
    }
}
