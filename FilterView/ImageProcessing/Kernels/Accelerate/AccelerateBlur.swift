//
//  AccelerateBlur.swift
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

/// Blurs the image with vImage: a Gaussian (bell-shaped, the most natural), a tent (a little crisper) or a box (even, and fastest at
/// any size). Edges are extended, so the border does not darken.
nonisolated struct AccelerateBlur: ImageFilter
{
    static let FilterName = "Accelerate Blur"

    var FilterType: ImageFilterTypes
    {
        .Accelerate
    }

    /// Blurs the image.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values use the defaults.
    ///   - "TYPE": `GAUSSIAN` (default), `TENT` or `BOX`.
    ///   - "RADIUS": How far the blur reaches, in pixels, 1 to 100. Default is 8.
    /// - Returns: The blurred image, the same size.
    /// - Throws: `FilterException` if the image cannot be read or vImage fails.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try Task.checkCancellation()
        let Kind = FilterOptionValues.Text(Options, "TYPE", Default: "GAUSSIAN")
        let Radius = min(max(Int(FilterOptionValues.Number(Options, "RADIUS", Default: 8).rounded()), 1), 100)
        let Width = Input.width
        let Height = Input.height
        let Pixels = try AcceleratePixels.Read(Input, Filter: Self.FilterName)
        let Size = UInt32(Radius * 2 + 1)
        let Flags = vImage_Flags(kvImageEdgeExtend)
        let Blurred: [UInt8]
        switch Kind
        {
            case "BOX":
                Blurred = try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: Self.FilterName)
                {
                    vImageBoxConvolve_ARGB8888($0, $1, nil, 0, 0, Size, Size, nil, Flags)
                }

            case "TENT":
                Blurred = try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: Self.FilterName)
                {
                    vImageTentConvolve_ARGB8888($0, $1, nil, 0, 0, Size, Size, nil, Flags)
                }

            default:
                let Kernel = Self.GaussianKernel(Radius: Radius)
                Blurred = try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: Self.FilterName)
                {
                    vImageSepConvolve_ARGB8888($0, $1, nil, 0, 0, Kernel, UInt32(Kernel.count), Kernel, UInt32(Kernel.count), 0, nil,
                                               Flags)
                }
        }
        return try AcceleratePixels.Make(Blurred, Width: Width, Height: Height, Filter: Self.FilterName)
    }

    /// A one-dimensional Gaussian that fades to almost nothing at `Radius` (three standard deviations), adding up to 1.
    static func GaussianKernel(Radius: Int) -> [Float]
    {
        let Spread = max(Double(Radius) / 3, 0.5)
        let Kernel = (-Radius ... Radius).map{Float(exp(-Double($0 * $0) / (2 * Spread * Spread)))}
        let Sum = Kernel.reduce(0, +)
        return Kernel.map{$0 / Sum}
    }
}
