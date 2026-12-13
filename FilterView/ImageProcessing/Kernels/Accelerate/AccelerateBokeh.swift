//
//  AccelerateBokeh.swift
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

/// A bokeh effect, the way an out-of-focus lens draws points of light: each bright spot spreads into the shape of the lens's
/// aperture (a hexagon, say). Made with vImage's dilate and a kernel in the shape of the aperture, so every pixel takes the brightest
/// value within that shape around it. A soft blur under it can stand in for the rest of the out-of-focus picture.
nonisolated struct AccelerateBokeh: ImageFilter
{
    static let FilterName = "Accelerate Bokeh"

    var FilterType: ImageFilterTypes
    {
        .Accelerate
    }

    /// Makes the bokeh.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values use the defaults.
    ///   - "SHAPE": The aperture: `HEXAGON` (default), `PENTAGON`, `OCTAGON`, `TRIANGLE`, `SQUARE` or `CIRCLE`.
    ///   - "RADIUS": How big each spot of light grows, in pixels, 1 to 40. Default is 10.
    ///   - "ROTATION": How far the shape is turned, in degrees. Default is 0.
    ///   - "SOFTEN": How much a Gaussian blur of the same size softens the result, 0 (none) to 1 (fully blurred). Default is 0.
    /// - Returns: The image with bokeh, the same size.
    /// - Throws: `FilterException` if the image cannot be read or vImage fails.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try Task.checkCancellation()
        let Sides = Self.Sides(FilterOptionValues.Text(Options, "SHAPE", Default: "HEXAGON"))
        let Radius = min(max(Int(FilterOptionValues.Number(Options, "RADIUS", Default: 10).rounded()), 1), 40)
        let Rotation = FilterOptionValues.Radians(Options, "ROTATION", DefaultDegrees: 0)
        let Soften = Float(min(max(FilterOptionValues.Number(Options, "SOFTEN", Default: 0), 0), 1))
        let Width = Input.width
        let Height = Input.height
        let Pixels = try AcceleratePixels.Read(Input, Filter: Self.FilterName)
        let Kernel = AcceleratePixels.ShapeKernel(Sides: Sides, Radius: Radius, Rotation: Rotation)
        let Size = vImagePixelCount(Radius * 2 + 1)
        var Spread = try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: Self.FilterName)
        {
            vImageDilate_ARGB8888($0, $1, 0, 0, Kernel, Size, Size, vImage_Flags(kvImageNoFlags))
        }
        if Soften > 0
        {
            try Task.checkCancellation()
            let Gaussian = AccelerateBlur.GaussianKernel(Radius: Radius)
            let Soft = try AcceleratePixels.Apply(Spread, Width: Width, Height: Height, Filter: Self.FilterName)
            {
                vImageSepConvolve_ARGB8888($0, $1, nil, 0, 0, Gaussian, UInt32(Gaussian.count), Gaussian, UInt32(Gaussian.count), 0,
                                           nil, vImage_Flags(kvImageEdgeExtend))
            }
            for Index in 0 ..< Spread.count
            {
                Spread[Index] = UInt8((Float(Spread[Index]) * (1 - Soften) + Float(Soft[Index]) * Soften).rounded())
            }
        }
        return try AcceleratePixels.Make(Spread, Width: Width, Height: Height, Filter: Self.FilterName)
    }

    /// The number of sides of an aperture shape; 0 for a circle.
    static func Sides(_ Shape: String) -> Int
    {
        switch Shape
        {
            case "TRIANGLE": return 3
            case "SQUARE": return 4
            case "PENTAGON": return 5
            case "OCTAGON": return 8
            case "CIRCLE": return 0
            default: return 6
        }
    }
}
