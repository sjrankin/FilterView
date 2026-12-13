//
//  AccelerateContrast.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 11/27/26.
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
import Accelerate

/// Strengthens contrast from the image's own histogram, with vImage. Each color channel is done on its own.
///
/// - Equalize: spreads the values so each level is used about equally; strong, and it brings out detail in flat areas.
/// - Stretch: spreads the values so the darkest becomes black and the lightest white, keeping their spacing.
/// - Ends-in stretch: the same, but a few percent at each end are let go to pure black or white first, so a handful of very dark or
///   very light pixels do not hold the stretch back.
nonisolated struct AccelerateContrast: ImageFilter
{
    static let FilterName = "Accelerate Histogram Contrast"

    var FilterType: ImageFilterTypes
    {
        .Accelerate
    }

    /// Strengthens the contrast.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values use the defaults.
    ///   - "METHOD": `EQUALIZE` (default), `STRETCH` or `ENDSIN`.
    ///   - "LOW": For ends-in stretch, the percent of the darkest values that become black, 0 to 49. Default is 1.
    ///   - "HIGH": For ends-in stretch, the percent of the lightest values that become white, 0 to 49. Default is 1.
    /// - Returns: Processed image, the same size, with the same alpha.
    /// - Throws: `FilterException` if the image cannot be read or vImage fails.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try Task.checkCancellation()
        let Method = FilterOptionValues.Text(Options, "METHOD", Default: "EQUALIZE")
        let Low = UInt32(min(max(FilterOptionValues.Number(Options, "LOW", Default: 1).rounded(), 0), 49))
        let High = UInt32(min(max(FilterOptionValues.Number(Options, "HIGH", Default: 1).rounded(), 0), 49))
        return try AcceleratePixels.ChangeColors(Input, Filter: Self.FilterName)
        {
            Pixels, Width, Height in
            let Flags = vImage_Flags(kvImageNoFlags)
            switch Method
            {
                case "STRETCH":
                    Pixels = try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: Self.FilterName)
                    {
                        vImageContrastStretch_ARGB8888($0, $1, Flags)
                    }

                case "ENDSIN":
                    let Lows = [UInt32](repeating: Low, count: 4)
                    let Highs = [UInt32](repeating: High, count: 4)
                    Pixels = try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: Self.FilterName)
                    {
                        vImageEndsInContrastStretch_ARGB8888($0, $1, Lows, Highs, Flags)
                    }

                default:
                    Pixels = try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: Self.FilterName)
                    {
                        vImageEqualization_ARGB8888($0, $1, Flags)
                    }
            }
        }
    }
}
