//
//  SoundLevels.swift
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

/// How loud each part of the sound being played is, from low notes to high, each 0 to 1.
nonisolated struct SoundLevels: Sendable, Equatable
{
    static let BandCount = 16

    var Bands = [Float](repeating: 0, count: BandCount)

    static let Silence = SoundLevels()

    /// The average over the bands.
    var Overall: Float
    {
        Bands.reduce(0, +) / Float(max(Bands.count, 1))
    }
}
