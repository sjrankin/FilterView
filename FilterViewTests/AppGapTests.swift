//
//  AppGapTests.swift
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
import UniformTypeIdentifiers
@testable import FilterView

struct AppGapTests
{
    /// Red at the top left, so turning can be seen.
    private func Corner() throws -> CGImage
    {
        var Bytes = [UInt8](repeating: 255, count: 4 * 4 * 4)
        for Y in 0 ..< 4
        {
            for X in 0 ..< 4 where !(X < 2 && Y < 2)
            {
                Bytes[(Y * 4 + X) * 4] = 0
            }
        }
        return try #require(PixelBuffer.Image(Bytes, Width: 4, Height: 4))
    }

    /// The pixels with much red, by number, row by row from the top.
    private func Red(_ Picture: CGImage) throws -> Set<Int>
    {
        let Bytes = try #require(PixelBuffer.Bytes(Picture, Width: 4, Height: 4))
        return Set((0 ..< 16).filter{Bytes[$0 * 4] > 200 && Bytes[$0 * 4 + 1] > 200})
    }

    @Test func FlippingMovesTheCorner() throws
    {
        let Picture = try Corner()
        #expect(try Red(Picture) == [0, 1, 4, 5])
        #expect(try Red(#require(Picture.Flipped(Horizontally: true))) == [2, 3, 6, 7])
        #expect(try Red(#require(Picture.Flipped(Vertically: true))) == [8, 9, 12, 13])
        #expect(try Red(#require(Picture.Flipped(Horizontally: true, Vertically: true))) == [10, 11, 14, 15])
    }

    @Test func TheDemoPatternHasAWhiteDisc() throws
    {
        let Pattern = try #require(CGImage.DemoPattern(Width: 320, Height: 180))
        #expect(Pattern.width == 320 && Pattern.height == 180)
        let Bytes = try #require(PixelBuffer.Bytes(Pattern, Width: 320, Height: 180))
        let Middle = (90 * 320 + 160) * 4
        #expect(Bytes[Middle] > 250 && Bytes[Middle + 1] > 250 && Bytes[Middle + 2] > 250)
        #expect(min(Bytes[0], Bytes[1], Bytes[2]) < 200)
    }

    @Test @MainActor func TheFrameRateIsThePicturesOfTheLastSecond()
    {
        let Meter = FrameRateMeter()
        let Start = ContinuousClock.now
        for Frame in 0 ..< 30
        {
            Meter.Tick(At: Start + .milliseconds(Frame * 100))
        }
        #expect(Meter.Rate(At: Start + .milliseconds(2900)) == 10)
        #expect(Meter.Rate(At: Start + .seconds(10)) == 0)
    }

    @Test func LaunchOptionsAreBumpCamGs()
    {
        let Options = LaunchOptions(Arguments: ["--image=/tmp/a=b.png", "--shape=hue pointers", "--height=Red", "--invert-height",
                                                "--columns=96", "--mode=Posterized", "--orbit=30,-15", "--shot=/tmp/s.png",
                                                "--shot-ui", "--delay=3", "-NSDocumentRevisionsDebugMode", "YES"])
        #expect(Options.ImagePath == "/tmp/a=b.png" && Options.ShotPath == "/tmp/s.png")
        #expect(Options.ShotWithControls && Options.Delay == 3 && Options.UsesRelief)
        #expect(Options.Relief == ["SHAPE": "Hue Pointers", "HEIGHTFROM": "RED", "INVERT": "true", "COLUMNS": "96",
                                   "COLORMODE": "POSTERIZED", "YAW": "30.0", "PITCH": "-15.0"])
        #expect(LaunchOptions(Arguments: ["-ApplePersistenceIgnoreState", "YES"]).IsEmpty)
        let Picture = LaunchOptions(Arguments: ["--image=a.png", "--shape=Nothing"])
        #expect(!Picture.IsEmpty && !Picture.UsesRelief)
    }

    @Test func TheLastPictureIsRemembered() throws
    {
        let Suite = "AppGapTests.\(UUID().uuidString)"
        let Defaults = try #require(UserDefaults(suiteName: Suite))
        defer
        {
            Defaults.removePersistentDomain(forName: Suite)
        }
        let Store = LastSourceStore(Defaults: Defaults)
        #expect(Store.Load() == nil)
        Store.SaveDemoPattern()
        #expect(Store.Load() == .DemoPattern)

        let File = URL.temporaryDirectory.appending(path: "\(Suite).png")
        try Data([1, 2, 3]).write(to: File)
        defer
        {
            try? FileManager.default.removeItem(at: File)
        }
        Store.Save(File: File)
        guard case .File(let Found) = Store.Load() else
        {
            Issue.record("The file was not remembered")
            return
        }
        #expect(Found.lastPathComponent == File.lastPathComponent)
        Store.Clear()
        #expect(Store.Load() == nil)
    }

    @Test @MainActor func SourceSettingsAreSavedAndJPEGIsJPEG() throws
    {
        let Suite = "AppGapTests.\(UUID().uuidString)"
        let Defaults = try #require(UserDefaults(suiteName: Suite))
        defer
        {
            Defaults.removePersistentDomain(forName: Suite)
        }
        let First = AppSettings(Defaults: Defaults)
        #expect(!First.MirrorCamera && !First.FlipVertical && !First.ShowFrameRate && First.CameraID.isEmpty)
        First.MirrorCamera = true
        First.FlipVertical = true
        First.CameraID = "abc"
        First.ShowFrameRate = true
        let Next = AppSettings(Defaults: Defaults)
        #expect(Next.MirrorCamera && Next.FlipVertical && Next.ShowFrameRate && Next.CameraID == "abc")

        let Encoded = try #require(BatchFiles.Encode(try Corner(), as: .jpeg))
        #expect(Array(Encoded.prefix(2)) == [0xFF, 0xD8])
    }
}
