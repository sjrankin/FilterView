//
//  AcceleratePixels.swift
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

/// What the Accelerate filters share: 8-bit RGBA pixels (as `PixelBuffer` makes them, premultiplied) handed to vImage, and the
/// steps around vImage's work.
///
/// vImage's `ARGB8888` functions treat the four channels alike whatever their order, so they work on RGBA as it is. Filters that
/// change colors (contrast, tone, histogram) work on un-premultiplied colors, so a half-transparent pixel is changed like an opaque
/// one, and they put the original alpha back afterwards. Filters that move pixels about (blur, bokeh, morphology) work on the
/// premultiplied pixels, which is what makes their edges with transparency come out right.
nonisolated enum AcceleratePixels
{
    /// The pixels of an image, for a filter named `Filter` (named in the error).
    /// - Throws: `FilterException` if the image cannot be read.
    static func Read(_ Input: CGImage, Filter: String) throws -> [UInt8]
    {
        guard let Pixels = PixelBuffer.Bytes(Input, Width: Input.width, Height: Input.height) else
        {
            throw FilterException(Message: "\(Filter) cannot read the image.")
        }
        return Pixels
    }

    /// An image from pixels.
    /// - Throws: `FilterException` if the image cannot be made.
    static func Make(_ Pixels: [UInt8], Width: Int, Height: Int, Filter: String) throws -> CGImage
    {
        guard let Made = PixelBuffer.Image(Pixels, Width: Width, Height: Height) else
        {
            throw FilterException(Message: "\(Filter) cannot make its image.")
        }
        return Made
    }

    /// Runs a vImage function that reads one buffer and writes another of the same size.
    /// - Parameter Pixels: 8-bit RGBA.
    /// - Parameter Work: Calls vImage with the source and destination buffers and returns its result.
    /// - Returns: The pixels vImage wrote.
    /// - Throws: `FilterException` if vImage reports an error.
    static func Apply(_ Pixels: [UInt8], Width: Int, Height: Int, Filter: String,
                      _ Work: (UnsafePointer<vImage_Buffer>, UnsafePointer<vImage_Buffer>) -> vImage_Error) throws -> [UInt8]
    {
        var Source = Pixels
        var Result = [UInt8](repeating: 0, count: Pixels.count)
        let Status = Source.withUnsafeMutableBytes
        {
            From in
            Result.withUnsafeMutableBytes
            {
                To in
                var Input = Buffer(From, Width: Width, Height: Height)
                var Output = Buffer(To, Width: Width, Height: Height)
                return Work(&Input, &Output)
            }
        }
        try Check(Status, Filter: Filter)
        return Result
    }

    /// Runs a vImage function on one buffer, changing it in place.
    /// - Throws: `FilterException` if vImage reports an error.
    static func Change(_ Pixels: inout [UInt8], Width: Int, Height: Int, Filter: String,
                       _ Work: (UnsafePointer<vImage_Buffer>) -> vImage_Error) throws
    {
        let Status = Pixels.withUnsafeMutableBytes
        {
            Bytes in
            var Image = Buffer(Bytes, Width: Width, Height: Height)
            return Work(&Image)
        }
        try Check(Status, Filter: Filter)
    }

    /// A vImage buffer over RGBA bytes.
    static func Buffer(_ Bytes: UnsafeMutableRawBufferPointer, Width: Int, Height: Int) -> vImage_Buffer
    {
        vImage_Buffer(data: Bytes.baseAddress, height: vImagePixelCount(Height), width: vImagePixelCount(Width), rowBytes: Width * 4)
    }

    /// Throws if vImage reported an error.
    static func Check(_ Status: vImage_Error, Filter: String) throws
    {
        guard Status == kvImageNoError else
        {
            throw FilterException(Message: "\(Filter) failed in vImage (error \(Status)).")
        }
    }

    /// Divides the colors by alpha, so they are the colors a fully opaque pixel would have.
    static func Unpremultiply(_ Pixels: inout [UInt8], Width: Int, Height: Int, Filter: String) throws
    {
        try Change(&Pixels, Width: Width, Height: Height, Filter: Filter)
        {
            vImageUnpremultiplyData_RGBA8888($0, $0, vImage_Flags(kvImageNoFlags))
        }
    }

    /// Multiplies the colors by alpha again.
    static func Premultiply(_ Pixels: inout [UInt8], Width: Int, Height: Int, Filter: String) throws
    {
        try Change(&Pixels, Width: Width, Height: Height, Filter: Filter)
        {
            vImagePremultiplyData_RGBA8888($0, $0, vImage_Flags(kvImageNoFlags))
        }
    }

    /// Puts alpha back as it was, after work that changed every channel.
    /// - Parameter Pixels: RGBA whose alpha is replaced.
    /// - Parameter Original: RGBA of the same size whose alpha is kept.
    static func RestoreAlpha(_ Pixels: inout [UInt8], From Original: [UInt8])
    {
        Pixels.withUnsafeMutableBufferPointer
        {
            To in
            Original.withUnsafeBufferPointer
            {
                From in
                for Index in Swift.stride(from: 3, to: To.count, by: 4)
                {
                    To[Index] = From[Index]
                }
            }
        }
    }

    /// Changes the colors of an image, leaving its alpha as it was: un-premultiplies, runs `Work` on the colors, puts the alpha back
    /// and premultiplies again.
    /// - Parameter Work: Changes un-premultiplied RGBA pixels. Whatever it does to alpha is undone.
    static func ChangeColors(_ Input: CGImage, Filter: String, _ Work: (inout [UInt8], Int, Int) throws -> Void) throws -> CGImage
    {
        let Width = Input.width
        let Height = Input.height
        let Original = try Read(Input, Filter: Filter)
        var Pixels = Original
        try Unpremultiply(&Pixels, Width: Width, Height: Height, Filter: Filter)
        let Straight = Pixels
        try Work(&Pixels, Width, Height)
        RestoreAlpha(&Pixels, From: Straight)
        try Premultiply(&Pixels, Width: Width, Height: Height, Filter: Filter)
        return try Make(Pixels, Width: Width, Height: Height, Filter: Filter)
    }

    /// A kernel of a regular polygon (or a circle) for vImage's dilate and erode: 0 inside the shape, 255 outside, so points outside
    /// are never chosen. It is `2 * Radius + 1` on each side.
    /// - Parameter Sides: How many sides; fewer than 3 makes a circle.
    /// - Parameter Radius: The distance from the center to a corner, in pixels.
    /// - Parameter Rotation: How far the shape is turned, in radians.
    static func ShapeKernel(Sides: Int, Radius: Int, Rotation: Double) -> [UInt8]
    {
        let Size = Radius * 2 + 1
        var Kernel = [UInt8](repeating: 255, count: Size * Size)
        let Reach = Double(Radius) + 0.5
        for Row in 0 ..< Size
        {
            for Column in 0 ..< Size
            {
                let X = Double(Column - Radius)
                let Y = Double(Row - Radius)
                let Distance = (X * X + Y * Y).squareRoot()
                var Inside = Distance <= Reach
                if Sides >= 3, Distance > 0
                {
                    // A regular polygon reaches out to its corners and only cos(pi / n) of that to the middle of each side.
                    let Wedge = 2 * Double.pi / Double(Sides)
                    let Angle = (atan2(Y, X) - Rotation).truncatingRemainder(dividingBy: Wedge)
                    let Within = (Angle < 0 ? Angle + Wedge : Angle) - Wedge / 2
                    Inside = Distance <= Reach * cos(Double.pi / Double(Sides)) / cos(Within)
                }
                if Inside
                {
                    Kernel[Row * Size + Column] = 0
                }
            }
        }
        return Kernel
    }
}
