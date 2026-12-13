//
//  AccelerateColorTone.swift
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

/// Color and tone adjustments in one pass each, with vImage: saturation with a color matrix, then exposure, white balance
/// (temperature and tint), contrast and gamma with one lookup table per channel.
nonisolated struct AccelerateColorTone: ImageFilter
{
    static let FilterName = "Accelerate Color Tone"

    var FilterType: ImageFilterTypes
    {
        .Accelerate
    }

    /// Adjusts the colors and tones.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values use the defaults, which leave the image as it is.
    ///   - "EXPOSURE": Brightness in photographic stops, -3 to 3; each stop doubles or halves the light. Default is 0.
    ///   - "CONTRAST": 0 (flat gray) to 2 (twice as strong), around the middle gray. Default is 1.
    ///   - "GAMMA": 0.2 to 5. Above 1 lightens the middle tones, below 1 darkens them; black and white stay put. Default is 1.
    ///   - "SATURATION": 0 (gray) to 3 (three times as colorful). Default is 1.
    ///   - "TEMPERATURE": -1 (cooler, bluer) to 1 (warmer, more orange). Default is 0.
    ///   - "TINT": -1 (greener) to 1 (more magenta). Default is 0.
    /// - Returns: Processed image, the same size, with the same alpha.
    /// - Throws: `FilterException` if the image cannot be read or vImage fails.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try Task.checkCancellation()
        let Settings = Adjustments(
            Exposure: min(max(FilterOptionValues.Number(Options, "EXPOSURE", Default: 0), -3), 3),
            Contrast: min(max(FilterOptionValues.Number(Options, "CONTRAST", Default: 1), 0), 2),
            Gamma: min(max(FilterOptionValues.Number(Options, "GAMMA", Default: 1), 0.2), 5),
            Saturation: min(max(FilterOptionValues.Number(Options, "SATURATION", Default: 1), 0), 3),
            Temperature: min(max(FilterOptionValues.Number(Options, "TEMPERATURE", Default: 0), -1), 1),
            Tint: min(max(FilterOptionValues.Number(Options, "TINT", Default: 0), -1), 1))
        return try AcceleratePixels.ChangeColors(Input, Filter: Self.FilterName)
        {
            Pixels, Width, Height in
            if Settings.Saturation != 1
            {
                let Matrix = Settings.SaturationMatrix()
                Pixels = try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: Self.FilterName)
                {
                    vImageMatrixMultiply_ARGB8888($0, $1, Matrix, 256, nil, nil, vImage_Flags(kvImageNoFlags))
                }
            }
            let Tables = Settings.Tables()
            // vImage names its tables for ARGB, but uses them in the order the channels are in memory: here red, green, blue, alpha.
            try AcceleratePixels.Change(&Pixels, Width: Width, Height: Height, Filter: Self.FilterName)
            {
                vImageTableLookUp_ARGB8888($0, $0, Tables[0], Tables[1], Tables[2], Tables[3], vImage_Flags(kvImageNoFlags))
            }
        }
    }

    /// The settings, and the matrix and tables made from them.
    struct Adjustments: Sendable
    {
        let Exposure: Double
        let Contrast: Double
        let Gamma: Double
        let Saturation: Double
        let Temperature: Double
        let Tint: Double

        /// The saturation as a color matrix for vImage, in 1/256ths: each color moves toward (below 1) or away from (above 1) the
        /// pixel's gray, its Rec. 709 luminance. Rows are the source channels and columns the result channels, in memory order (red,
        /// green, blue, alpha); alpha passes through.
        func SaturationMatrix() -> [Int16]
        {
            let Weights = [0.2126, 0.7152, 0.0722]
            var Matrix = [Int16](repeating: 0, count: 16)
            for Source in 0 ..< 3
            {
                for Result in 0 ..< 3
                {
                    let Value = (1 - Saturation) * Weights[Source] + (Source == Result ? Saturation : 0)
                    Matrix[Source * 4 + Result] = Int16((Value * 256).rounded())
                }
            }
            Matrix[15] = 256
            return Matrix
        }

        /// One lookup table per channel in memory order (red, green, blue, alpha): exposure, white balance, contrast, then gamma.
        /// Alpha's table changes nothing.
        func Tables() -> [[UInt8]]
        {
            let Gain = pow(2, Exposure)
            // White balance as gains on red, green and blue.
            let Balance = [1 + 0.25 * Temperature, 1 - 0.2 * Tint, 1 - 0.25 * Temperature]
            var Tables = (0 ..< 3).map
            {
                Channel in
                (0 ... 255).map
                {
                    Level -> UInt8 in
                    var Value = Double(Level) / 255 * Gain * Balance[Channel]
                    Value = (Value - 0.5) * Contrast + 0.5
                    Value = pow(min(max(Value, 0), 1), 1 / Gamma)
                    return UInt8((min(max(Value, 0), 1) * 255).rounded())
                }
            }
            Tables.append((0 ... 255).map{UInt8($0)})
            return Tables
        }
    }
}
