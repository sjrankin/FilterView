//
//  SoundAnalyzer.swift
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
import Accelerate

/// Turns samples of sound into the level of each band. Levels rise at once and fall gradually, and follow how loud the sound has
/// been lately, so that quiet music still moves and silence does not.
nonisolated struct SoundAnalyzer
{
    /// Samples looked at each time.
    static let WindowSize = 2048
    /// The lowest and highest frequencies of the bands, in hertz.
    static let Lowest: Double = 40
    static let Highest: Double = 16000
    /// How far below the loudest recent band a band reads as nothing, in decibels.
    static let Range: Float = 36
    /// The quietest that the loudest band is taken to be, so that faint noise stays low.
    static let QuietestPeak: Float = -36
    /// How much of its full height a level can fall in a second.
    static let FallPerSecond: Float = 2.5

    private(set) var Levels = SoundLevels.Silence
    private var Peak = SoundAnalyzer.QuietestPeak
    private let Window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: WindowSize, isHalfWindow: false)
    private let Transform = try? vDSP.DiscreteFourierTransform(count: WindowSize, direction: .forward,
                                                               transformType: .complexComplex, ofType: Float.self)

    /// The frequency at which a band starts; band `BandCount` is where the last one ends. Each is the same number of times the one
    /// before, as pitches are heard.
    static func Edge(_ Band: Int) -> Double
    {
        Lowest * pow(Highest / Lowest, Double(Band) / Double(SoundLevels.BandCount))
    }

    /// - Parameter Samples: The newest sound, one channel. Shorter than `WindowSize` is taken as silence before it.
    /// - Parameter SampleRate: Samples each second.
    /// - Parameter Elapsed: Seconds since the last call.
    /// - Returns: The levels now.
    @discardableResult
    mutating func Analyze(_ Samples: [Float], SampleRate: Double, Elapsed: Float) -> SoundLevels
    {
        let Count = SoundAnalyzer.WindowSize
        var Input = [Float](repeating: 0, count: Count)
        let Kept = Samples.suffix(Count)
        Input.replaceSubrange((Count - Kept.count)..., with: Kept)
        guard let Transform else
        {
            return Levels
        }
        let Windowed = vDSP.multiply(Input, Window)
        let (Real, Imaginary) = Transform.transform(real: Windowed, imaginary: [Float](repeating: 0, count: Count))

        // A sine of amplitude 1 reads as 0 decibels.
        let Scale = 2 / max(vDSP.sum(Window), 1)
        let BinWidth = max(SampleRate, 1) / Double(Count)
        let Decibels: [Float] = (0 ..< SoundLevels.BandCount).map
        {
            Band in
            let First = min(max(Int(SoundAnalyzer.Edge(Band) / BinWidth), 1), Count / 2 - 1)
            let Past = min(max(Int(SoundAnalyzer.Edge(Band + 1) / BinWidth), First + 1), Count / 2)
            var Loudest: Float = 0
            for Bin in First ..< Past
            {
                Loudest = max(Loudest, hypot(Real[Bin], Imaginary[Bin]) * Scale)
            }
            // Music is weaker the higher it goes, so higher bands are raised, 3 decibels an octave.
            let Octaves = max(log2(SoundAnalyzer.Edge(Band) / 200), 0)
            return Loudest > 0.0001 ? 20 * log10(Loudest) + Float(Octaves * 3) : -200
        }

        Peak = max(Decibels.max() ?? -200, Peak - 6 * Elapsed, SoundAnalyzer.QuietestPeak)
        let Floor = Peak - SoundAnalyzer.Range
        for Band in 0 ..< SoundLevels.BandCount
        {
            let Now = min(max((Decibels[Band] - Floor) / SoundAnalyzer.Range, 0), 1)
            Levels.Bands[Band] = max(Now, Levels.Bands[Band] - SoundAnalyzer.FallPerSecond * Elapsed)
        }
        return Levels
    }
}
