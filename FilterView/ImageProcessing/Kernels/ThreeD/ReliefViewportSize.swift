//
//  ReliefViewportSize.swift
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

/// Size in pixels of the area a 3D view fills on screen, which is the size its picture is drawn at, whatever the shape of the
/// picture it was made from.
nonisolated struct ReliefViewportSize: Sendable, Equatable
{
    /// The longest side drawn for a still picture.
    static let Longest = 2560
    /// The longest side drawn for each frame of live video.
    static let LongestLive = 1600

    let Width: Int
    let Height: Int

    /// - Returns: `nil` if either side is too small to draw.
    init?(Width: Int, Height: Int)
    {
        guard Width >= 16 && Height >= 16 else
        {
            return nil
        }
        // Even, as video needs.
        self.Width = Width & ~1
        self.Height = Height & ~1
    }

    /// - Parameter Points: Size of the area on screen.
    /// - Parameter Scale: Pixels to the point.
    init?(Points: CGSize, Scale: CGFloat)
    {
        self.init(Width: Int((Points.width * Scale).rounded()), Height: Int((Points.height * Scale).rounded()))
    }

    /// - Parameter Text: As `Text` gives it.
    init?(Text: String)
    {
        let Sides = Text.split(separator: "x").compactMap{Int($0)}
        guard Sides.count == 2 else
        {
            return nil
        }
        self.init(Width: Sides[0], Height: Sides[1])
    }

    /// The size as a filter option.
    var Text: String
    {
        "\(Width)x\(Height)"
    }

    var Size: CGSize
    {
        CGSize(width: Width, height: Height)
    }

    /// The same shape, no longer than a length on its longest side.
    func Limited(To Length: Int) -> ReliefViewportSize
    {
        let Longer = max(Width, Height)
        guard Longer > Length else
        {
            return self
        }
        return ReliefViewportSize(Width: Width * Length / Longer, Height: Height * Length / Longer) ?? self
    }
}
