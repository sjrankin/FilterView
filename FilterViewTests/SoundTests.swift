//
//  SoundTests.swift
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

struct SoundTests
{
    private func Tone(_ Frequency: Double, Loudness: Float = 0.5) -> [Float]
    {
        (0 ..< SoundAnalyzer.WindowSize).map{Loudness * Float(sin(2 * .pi * Frequency * Double($0) / 48000))}
    }

    @Test func ATonesBandIsTheLoudest() throws
    {
        for (Frequency, Band) in [(100.0, 2), (1000.0, 8), (8000.0, 14)]
        {
            #expect(SoundAnalyzer.Edge(Band) <= Frequency && Frequency < SoundAnalyzer.Edge(Band + 1))
            var Analyzer = SoundAnalyzer()
            let Levels = Analyzer.Analyze(Tone(Frequency), SampleRate: 48000, Elapsed: 0.03)
            let Loudest = try #require(Levels.Bands.indices.max{Levels.Bands[$0] < Levels.Bands[$1]})
            #expect(Loudest == Band && Levels.Bands[Band] > 0.9)
        }
    }

    @Test func SilenceIsFlatAndLevelsFallGradually()
    {
        var Analyzer = SoundAnalyzer()
        let Quiet = [Float](repeating: 0, count: SoundAnalyzer.WindowSize)
        #expect(Analyzer.Analyze(Quiet, SampleRate: 48000, Elapsed: 0.03) == .Silence)
        Analyzer.Analyze(Tone(1000), SampleRate: 48000, Elapsed: 0.03)
        let Just = Analyzer.Analyze(Quiet, SampleRate: 48000, Elapsed: 0.1)
        #expect(Just.Bands[8] > 0.6 && Just.Bands[8] < 0.8)
        #expect(Analyzer.Analyze(Quiet, SampleRate: 48000, Elapsed: 1) == .Silence)
    }

    /// Red cells rise with low notes and blue cells with high ones.
    @Test @MainActor func HuePicksTheSoundThatRaisesACell() async throws
    {
        var Low = SoundLevels()
        Low.Bands[0] = 1
        var High = SoundLevels()
        High.Bands[12] = 1
        High.Bands[13] = 1
        let Red = try #require(PixelBuffer.Image(Array(Array(repeating: [UInt8(255), 0, 0, 255], count: 64 * 64).joined()),
                                                 Width: 64, Height: 64))
        let Blue = try #require(PixelBuffer.Image(Array(Array(repeating: [UInt8(0), 0, 255, 255], count: 64 * 64).joined()),
                                                  Width: 64, Height: 64))
        func Drawn(_ Picture: CGImage, _ Heard: SoundLevels) async throws -> [UInt8]
        {
            var Settings = ReliefSettings(Options: ["HEIGHTFROM": "SOUND", "COLUMNS": "8", "YAW": "40", "PITCH": "30"])
            Settings.Sound = Heard
            let Made = try await MetalProcessor.Shared.RenderRelief(Picture, Settings: Settings)
            return try #require(PixelBuffer.Bytes(Made, Width: 64, Height: 64))
        }
        #expect(try await Drawn(Red, Low) != Drawn(Red, .Silence))
        #expect(try await Drawn(Red, High) == Drawn(Red, .Silence))
        #expect(try await Drawn(Blue, High) != Drawn(Blue, .Silence))
        #expect(try await Drawn(Blue, Low) == Drawn(Blue, .Silence))
    }
}
