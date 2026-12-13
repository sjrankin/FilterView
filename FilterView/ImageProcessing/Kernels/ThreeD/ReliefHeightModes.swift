//
//  ReliefHeightModes.swift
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

/// What of a cell's color sets its height. The raw values are what the "HEIGHTFROM" option holds.
nonisolated enum ReliefHeightModes: String, CaseIterable, Sendable
{
    case None = "NONE"
    case Brightness = "BRIGHTNESS"
    case Red = "RED"
    case Green = "GREEN"
    case Blue = "BLUE"
    case Saturation = "SATURATION"
    /// Saturation weighted by brightness, so dark cells stay low.
    case Colorfulness = "COLORFULNESS"
    case Hue = "HUE"
    /// The loudness of the sound the Mac is playing: each cell's hue picks which part of it, low notes for red to high for violet.
    case Sound = "SOUND"

    /// The number the shader knows the mode by.
    var ShaderCode: Float
    {
        Float(ReliefHeightModes.allCases.firstIndex(of: self) ?? 0)
    }
}
