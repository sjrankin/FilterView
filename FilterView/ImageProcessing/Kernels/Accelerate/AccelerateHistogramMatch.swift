//
//  AccelerateHistogramMatch.swift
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

/// Gives the image the color histogram of another image (histogram specification, with vImage): its tones and colors are remapped,
/// channel by channel, so that they are spread the way the reference image's are. A photo can take on the look of another, such as
/// a warm sunset's palette or a faded print's.
///
/// The reference is chosen with the option's Choose Image button, which measures the image then and keeps only its histogram (see
/// `ReferenceHistogram`).
nonisolated struct AccelerateHistogramMatch: ImageFilter
{
    static let FilterName = "Accelerate Histogram Match"

    var FilterType: ImageFilterTypes
    {
        .Accelerate
    }

    /// Matches the histogram.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values use the defaults.
    ///   - "REFERENCE": The reference image's histogram, as made by `ReferenceHistogram.Value`. With none, the image is returned as it is.
    ///   - "STRENGTH": How much of the change to use, 0 (none) to 1 (all of it). Default is 1.
    /// - Returns: Processed image, the same size, with the same alpha.
    /// - Throws: `FilterException` if the image cannot be read or vImage fails.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try Task.checkCancellation()
        guard let Reference = ReferenceHistogram.Read(FilterOptionValues.Text(Options, "REFERENCE", Default: "")) else
        {
            return Input
        }
        let Strength = min(max(FilterOptionValues.Number(Options, "STRENGTH", Default: 1), 0), 1)
        return try AcceleratePixels.ChangeColors(Input, Filter: Self.FilterName)
        {
            Pixels, Width, Height in
            let Before = Pixels
            let Total = Width * Height
            // vImage wants the counts the image would have if it matched exactly, so the reference's shares are scaled to this image's
            // size. Alpha is put back afterwards, so its target does not matter.
            var Targets = Reference.Channels.map{Self.Counts($0, Total: Total)}
            Targets.append(Self.Counts([Double](repeating: 1, count: 256), Total: Total))
            let Matched = try Self.Specify(Pixels, Width: Width, Height: Height, Targets: Targets)
            Pixels = Matched
            if Strength < 1
            {
                for Index in 0 ..< Pixels.count
                {
                    Pixels[Index] = UInt8((Double(Before[Index]) * (1 - Strength) + Double(Matched[Index]) * Strength).rounded())
                }
            }
        }
    }

    /// Shares turned into whole counts that add up to `Total`.
    static func Counts(_ Shares: [Double], Total: Int) -> [vImagePixelCount]
    {
        let Sum = Shares.reduce(0, +)
        guard Sum > 0 else
        {
            return [vImagePixelCount](repeating: vImagePixelCount(Total / 256), count: 256)
        }
        var Counts = Shares.map{vImagePixelCount(($0 / Sum * Double(Total)).rounded(.down))}
        // Rounding down leaves a few over; they go to the most common level.
        let Left = Total - Counts.reduce(0){$0 + Int($1)}
        if let Most = Shares.indices.max(by: {Shares[$0] < Shares[$1]})
        {
            Counts[Most] += vImagePixelCount(max(Left, 0))
        }
        return Counts
    }

    /// Runs vImage's histogram specification.
    /// - Parameter Targets: The counts wanted for each channel, in memory order (red, green, blue, alpha).
    private static func Specify(_ Pixels: [UInt8], Width: Int, Height: Int, Targets: [[vImagePixelCount]]) throws -> [UInt8]
    {
        try Targets[0].withUnsafeBufferPointer
        {
            Red in
            try Targets[1].withUnsafeBufferPointer
            {
                Green in
                try Targets[2].withUnsafeBufferPointer
                {
                    Blue in
                    try Targets[3].withUnsafeBufferPointer
                    {
                        Alpha in
                        var Tables: [UnsafePointer<vImagePixelCount>?] = [Red.baseAddress, Green.baseAddress, Blue.baseAddress,
                                                                          Alpha.baseAddress]
                        return try Tables.withUnsafeMutableBufferPointer
                        {
                            Pointers in
                            guard let Base = Pointers.baseAddress else
                            {
                                throw FilterException(Message: "\(FilterName) has no histogram to match.")
                            }
                            return try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: FilterName)
                            {
                                vImageHistogramSpecification_ARGB8888($0, $1, Base, vImage_Flags(kvImageNoFlags))
                            }
                        }
                    }
                }
            }
        }
    }
}
