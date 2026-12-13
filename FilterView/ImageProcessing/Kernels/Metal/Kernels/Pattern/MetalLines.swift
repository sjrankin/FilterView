//
//  MetalLines.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/12/26.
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

/// Paints evenly spaced vertical or horizontal lines into an image, using the `PatternLines` Metal kernel.
struct MetalLines: ImageFilter
{
    static let FilterName = "Metal Lines"

    var FilterType: ImageFilterTypes
    {
        .Metal
    }

    /// Paints lines into the image.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values use the defaults.
    ///   - "ORIENTATION": `VERTICAL` (default) or `HORIZONTAL`.
    ///   - "THICKNESS": Line thickness in pixels, at least 1. Default is 8.
    ///   - "GAP": Pixels between lines, at least 0. Default is 8.
    ///   - "FILL": What the pattern shows: `COLOR` (default), or `INVERTED`, the image with its top left corner at the bottom right.
    ///   - "COLOR": Line color, `RRGGBB` or `RRGGBBAA`. It replaces the pixels, so alpha 0 makes clear lines. Default is black.
    ///   - "BLEND": `true` lays the color over the image instead, so the image shows through a color with alpha below 1.
    ///   Default is false.
    ///   - "GRAYSCALE": `true` turns the image between the lines gray. Default is false.
    /// - Returns: Processed image, the same size.
    /// - Throws: Throws exceptions on error.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        let Color = FilterOptionValues.Color(Options, "COLOR", Default: [0, 0, 0, 1])
        let Gray: Float = FilterOptionValues.Flag(Options, "GRAYSCALE") ? 1 : 0
        let Blend: Float = FilterOptionValues.Flag(Options, "BLEND") ? 1 : 0
        let Inverted: Float = FilterOptionValues.Text(Options, "FILL", Default: "COLOR") == "INVERTED" ? 1 : 0
        let Thickness = min(max(FilterOptionValues.Number(Options, "THICKNESS", Default: 8), 1), 10_000)
        let Gap = min(max(FilterOptionValues.Number(Options, "GAP", Default: 8), 0), 10_000)
        let Vertical: Float = FilterOptionValues.Text(Options, "ORIENTATION", Default: "VERTICAL") == "HORIZONTAL" ? 0 : 1
        let Parameters: [Float] = [Color[0], Color[1], Color[2], Color[3], Gray, Blend, Inverted, Float(Thickness), Float(Gap), Vertical]
        return try await MetalProcessor.Shared.Run(Kernel: "PatternLines", On: Input, Parameters: Parameters)
    }
}
