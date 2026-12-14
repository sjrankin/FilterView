//
//  TestImage.swift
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

import CoreGraphics
import Foundation

/// The built-in test pictures offered by the Load button. They are made when chosen, so there are no files to keep.
nonisolated enum TestImage: String, CaseIterable, Identifiable
{
    /// Every hue, left to right, at full saturation and brightness.
    case HueProgression = "Hue Progression"
    /// Hue left to right, brightness falling from full at the top to black at the bottom.
    case HueAndBrightness = "Hue and Brightness"
    /// Hue left to right, saturation falling from full at the top to white at the bottom.
    case HueAndSaturation = "Hue and Saturation"
    /// A smooth gray ramp above the same ramp in eleven flat steps.
    case Grayscale = "Grayscale Ramp and Steps"
    /// Eight vertical bars: white, the primary and secondary colors, and black.
    case ColorBars = "Color Bars"
    /// Hard-edged shapes on a checkerboard, for filters that look for edges.
    case Shapes = "Shapes and Edges"

    var id: String { rawValue }

    /// The bars of `ColorBars`, left to right.
    static let BarColors: [SIMD3<Double>] = [SIMD3(1, 1, 1), SIMD3(1, 1, 0), SIMD3(0, 1, 1), SIMD3(0, 1, 0),
                                             SIMD3(1, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 0, 0)]

    /// The number of flat steps in `Grayscale`.
    static let GrayStepCount = 11

    /// Draws the picture.
    func Picture(Width: Int = 1280, Height: Int = 720) -> CGImage?
    {
        CGImage.Drawn(Width: Width, Height: Height)
        {
            X, Y in
            // From 0 at the left and top to 1 at the right and bottom, so both ends of a ramp are present.
            let U = Double(X) / Double(max(Width - 1, 1))
            let V = Double(Y) / Double(max(Height - 1, 1))
            switch self
            {
                case .HueProgression:
                    return TestImage.RGB(Hue: U, Saturation: 1, Brightness: 1)

                case .HueAndBrightness:
                    return TestImage.RGB(Hue: U, Saturation: 1, Brightness: 1 - V)

                case .HueAndSaturation:
                    return TestImage.RGB(Hue: U, Saturation: 1 - V, Brightness: 1)

                case .Grayscale:
                    let Count = TestImage.GrayStepCount
                    let Step = Double(min(X * Count / Width, Count - 1)) / Double(Count - 1)
                    return SIMD3(repeating: V < 0.5 ? U : Step)

                case .ColorBars:
                    return TestImage.BarColors[min(X * TestImage.BarColors.count / Width, TestImage.BarColors.count - 1)]

                case .Shapes:
                    return TestImage.Shape(X: Double(X), Y: Double(Y), Width: Double(Width), Height: Double(Height))
            }
        }
    }

    /// A disc, a square and a diamond on a gray checkerboard.
    private static func Shape(X: Double, Y: Double, Width: Double, Height: Double) -> SIMD3<Double>
    {
        // Everything is sized from the height, so the shapes keep their proportions at any size.
        let Radius = Height * 0.22
        let Across = Y - Height * 0.5
        if hypot(X - Width * 0.22, Across) < Radius
        {
            return SIMD3(0.9, 0.15, 0.1)
        }
        if max(abs(X - Width * 0.5), abs(Across)) < Radius * 0.85
        {
            return SIMD3(0.1, 0.65, 0.2)
        }
        if abs(X - Width * 0.78) + abs(Across) < Radius * 1.2
        {
            return SIMD3(0.1, 0.25, 0.9)
        }
        let Square = max(Height / 9, 1)
        let IsDark = (Int(X / Square) + Int(Y / Square)) % 2 == 0
        return SIMD3(repeating: IsDark ? 0.3 : 0.8)
    }

    /// Converts hue, saturation and brightness, each from 0 to 1, to red, green and blue. A hue of 1 is the same red as 0.
    static func RGB(Hue: Double, Saturation: Double, Brightness: Double) -> SIMD3<Double>
    {
        let Sector = Hue.truncatingRemainder(dividingBy: 1) * 6
        let Pure = SIMD3(min(max(abs(Sector - 3) - 1, 0), 1),
                         min(max(2 - abs(Sector - 2), 0), 1),
                         min(max(2 - abs(Sector - 4), 0), 1))
        return (SIMD3(repeating: 1 - Saturation) + Pure * Saturation) * Brightness
    }
}
