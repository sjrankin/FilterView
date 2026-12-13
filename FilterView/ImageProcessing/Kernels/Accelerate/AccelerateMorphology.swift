//
//  AccelerateMorphology.swift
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

/// Morphology with vImage: grows or shrinks the light parts of an image within a square or round neighborhood, and the operations
/// made from those two.
///
/// - Dilate: every pixel takes the lightest value around it, so light shapes grow and dark ones shrink.
/// - Erode: the darkest value, so light shapes shrink and dark ones grow.
/// - Open (erode, then dilate): removes light specks smaller than the shape, keeping the larger shapes as they were.
/// - Close (dilate, then erode): fills dark specks and gaps smaller than the shape.
/// - Gradient (dilate minus erode): the outlines of the shapes.
/// - Top Hat (the image minus its opening): only the light details smaller than the shape.
/// - Black Hat (the closing minus the image): only the dark details smaller than the shape.
///
/// A square uses vImage's max and min, which take the same time at any size; a circle uses its dilate and erode with a round kernel.
nonisolated struct AccelerateMorphology: ImageFilter
{
    static let FilterName = "Accelerate Morphology"

    var FilterType: ImageFilterTypes
    {
        .Accelerate
    }

    /// Runs the operation.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values use the defaults.
    ///   - "OPERATION": `DILATE` (default), `ERODE`, `OPEN`, `CLOSE`, `GRADIENT`, `TOPHAT` or `BLACKHAT`.
    ///   - "SHAPE": `SQUARE` (default) or `CIRCLE`.
    ///   - "RADIUS": The size of the neighborhood, in pixels from the center, 1 to 30. Default is 3.
    /// - Returns: Processed image, the same size. Gradient, Top Hat and Black Hat keep the image's own alpha.
    /// - Throws: `FilterException` if the image cannot be read or vImage fails.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try Task.checkCancellation()
        let Operation = FilterOptionValues.Text(Options, "OPERATION", Default: "DILATE")
        let Round = FilterOptionValues.Text(Options, "SHAPE", Default: "SQUARE") == "CIRCLE"
        let Radius = min(max(Int(FilterOptionValues.Number(Options, "RADIUS", Default: 3).rounded()), 1), 30)
        let Width = Input.width
        let Height = Input.height
        let Pixels = try AcceleratePixels.Read(Input, Filter: Self.FilterName)
        let Shape = Neighborhood(Radius: Radius, Round: Round)

        let Result: [UInt8]
        switch Operation
        {
            case "ERODE":
                Result = try Shape.Erode(Pixels, Width: Width, Height: Height)

            case "OPEN":
                Result = try Shape.Dilate(try Shape.Erode(Pixels, Width: Width, Height: Height), Width: Width, Height: Height)

            case "CLOSE":
                Result = try Shape.Erode(try Shape.Dilate(Pixels, Width: Width, Height: Height), Width: Width, Height: Height)

            case "GRADIENT":
                let Grown = try Shape.Dilate(Pixels, Width: Width, Height: Height)
                let Shrunk = try Shape.Erode(Pixels, Width: Width, Height: Height)
                Result = Self.Difference(Grown, Shrunk, Alpha: Pixels)

            case "TOPHAT":
                let Opened = try Shape.Dilate(try Shape.Erode(Pixels, Width: Width, Height: Height), Width: Width, Height: Height)
                Result = Self.Difference(Pixels, Opened, Alpha: Pixels)

            case "BLACKHAT":
                let Closed = try Shape.Erode(try Shape.Dilate(Pixels, Width: Width, Height: Height), Width: Width, Height: Height)
                Result = Self.Difference(Closed, Pixels, Alpha: Pixels)

            default:
                Result = try Shape.Dilate(Pixels, Width: Width, Height: Height)
        }
        return try AcceleratePixels.Make(Result, Width: Width, Height: Height, Filter: Self.FilterName)
    }

    /// The neighborhood every pixel looks at, and the two operations everything else is made of.
    struct Neighborhood: Sendable
    {
        let Radius: Int
        let Round: Bool
        /// For a round neighborhood, its kernel: 0 inside the circle, 255 outside.
        let Kernel: [UInt8]

        init(Radius: Int, Round: Bool)
        {
            self.Radius = Radius
            self.Round = Round
            Kernel = Round ? AcceleratePixels.ShapeKernel(Sides: 0, Radius: Radius, Rotation: 0) : []
        }

        /// Every pixel takes the largest value of each channel around it.
        func Dilate(_ Pixels: [UInt8], Width: Int, Height: Int) throws -> [UInt8]
        {
            let Size = Radius * 2 + 1
            return try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: AccelerateMorphology.FilterName)
            {
                Round
                    ? vImageDilate_ARGB8888($0, $1, 0, 0, Kernel, vImagePixelCount(Size), vImagePixelCount(Size),
                                            vImage_Flags(kvImageNoFlags))
                    : vImageMax_ARGB8888($0, $1, nil, 0, 0, vImagePixelCount(Size), vImagePixelCount(Size),
                                         vImage_Flags(kvImageEdgeExtend))
            }
        }

        /// Every pixel takes the smallest value of each channel around it.
        func Erode(_ Pixels: [UInt8], Width: Int, Height: Int) throws -> [UInt8]
        {
            guard Round else
            {
                let Size = vImagePixelCount(Radius * 2 + 1)
                return try AcceleratePixels.Apply(Pixels, Width: Width, Height: Height, Filter: AccelerateMorphology.FilterName)
                {
                    vImageMin_ARGB8888($0, $1, nil, 0, 0, Size, Size, vImage_Flags(kvImageEdgeExtend))
                }
            }
            // vImage's erode does not read a shaped kernel the way its dilate does (with the same kernel it turns everything black).
            // The smallest value around a pixel is the largest of the inverted values, inverted back, so dilate does it instead.
            return Self.Inverted(try Dilate(Self.Inverted(Pixels), Width: Width, Height: Height))
        }

        /// Every channel turned over, 255 minus its value. The smallest values become the largest.
        private static func Inverted(_ Pixels: [UInt8]) -> [UInt8]
        {
            Pixels.map{255 - $0}
        }
    }

    /// One image's colors minus another's, never below zero, with the alpha of a third. The differences are measured on the colors
    /// as they would be if opaque, so a half-transparent edge is not mistaken for a darker one.
    /// - Parameter Larger: RGBA, premultiplied.
    /// - Parameter Smaller: RGBA, premultiplied.
    /// - Parameter Alpha: RGBA whose alpha the result keeps.
    static func Difference(_ Larger: [UInt8], _ Smaller: [UInt8], Alpha: [UInt8]) -> [UInt8]
    {
        var Result = [UInt8](repeating: 0, count: Larger.count)
        for Pixel in Swift.stride(from: 0, to: Larger.count, by: 4)
        {
            let Kept = Alpha[Pixel + 3]
            let Scale = Float(Kept) / 255
            for Channel in 0 ..< 3
            {
                let Big = Straight(Larger, Pixel, Channel)
                let Small = Straight(Smaller, Pixel, Channel)
                Result[Pixel + Channel] = UInt8((max(Big - Small, 0) * Scale).rounded())
            }
            Result[Pixel + 3] = Kept
        }
        return Result
    }

    /// A channel of a premultiplied pixel as it would be if the pixel were opaque, 0 to 255.
    private static func Straight(_ Pixels: [UInt8], _ Pixel: Int, _ Channel: Int) -> Float
    {
        let Alpha = Float(Pixels[Pixel + 3])
        return Alpha > 0 ? min(Float(Pixels[Pixel + Channel]) * 255 / Alpha, 255) : 0
    }
}
