//
//  RegionSmoothing.swift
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

/// Smooths the shapes of the flat-colored regions of an image, such as the output of K-Means, Posterize or Color Region: jagged,
/// stair-stepped edges become smooth curves, notches fill in, and specks and slivers narrower than the smoothing size go to the
/// regions around them. Each region keeps its exact color; only its outline changes.
///
/// Each color is a region. For every region, a map of where it is is blurred with a bell-shaped blur (three box blurs, from
/// Accelerate), and each pixel takes the color of the region with the most weight around it: a vote among its neighbors, counting
/// near ones more. A pixel whose own region ties for the most keeps its color, so nothing moves without reason.
///
/// An image with more than `MaxRegions` colors, such as a photo, is first reduced to a few colors with k-means, so that it has
/// regions to smooth.
nonisolated struct RegionSmoothing: ImageFilter
{
    static let FilterName = "Region Smoothing"

    /// The most colors an image can have to be smoothed as it is. More than this and it is reduced to `COLORS` colors first.
    static let MaxRegions = 64

    /// The most pixels used to find the colors a photo is reduced to.
    static let SampleLimit = 40000

    var FilterType: ImageFilterTypes
    {
        .Accelerate
    }

    /// Smooths the regions.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values use the defaults.
    ///   - "AMOUNT": How much to smooth, in pixels, 1 to 50: about the size of the steps, notches and specks that are smoothed away.
    ///   Default is 6.
    ///   - "PASSES": How many times to smooth, 1 to 5. More passes round the shapes more. Default is 1.
    ///   - "COLORS": For an image with more than `MaxRegions` colors, how many colors it is reduced to first, 2 to 32. Default is 8.
    ///   - "SOFT": "true" for soft (anti-aliased) edges: pixels near a boundary blend the colors on either side of it, and the insides
    ///   of the regions are untouched. Default is hard edges, where every pixel is exactly one region's color.
    ///   - "SOFTNESS": With soft edges, about how wide the blend across a boundary is, in pixels, 0.5 to 8. Default is 1.5.
    /// - Returns: Processed image, the same size.
    /// - Throws: `FilterException` if the image cannot be read or made.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try Task.checkCancellation()
        let Amount = min(max(Int(FilterOptionValues.Number(Options, "AMOUNT", Default: 6).rounded()), 1), 50)
        let Passes = min(max(Int(FilterOptionValues.Number(Options, "PASSES", Default: 1).rounded()), 1), 5)
        let Colors = min(max(Int(FilterOptionValues.Number(Options, "COLORS", Default: 8).rounded()), 2), 32)
        let Soft = FilterOptionValues.Flag(Options, "SOFT")
        let Softness = min(max(FilterOptionValues.Number(Options, "SOFTNESS", Default: 1.5), 0.5), 8)
        let Width = Input.width
        let Height = Input.height
        guard let Pixels = PixelBuffer.Bytes(Input, Width: Width, Height: Height) else
        {
            throw FilterException(Message: "Region Smoothing cannot read the image.")
        }
        let Found = RegionSmoothing.Regions(Pixels: Pixels, Width: Width, Height: Height, Colors: Colors)
        // One color is one region, with nothing to smooth against.
        guard Found.Palette.count > 1 else
        {
            return Input
        }
        var Labels = Found.Labels
        for _ in 0 ..< Passes
        {
            Labels = try RegionSmoothing.Smooth(Labels: Labels, Count: Found.Palette.count, Width: Width, Height: Height,
                                                Amount: Amount)
        }
        var Made = RegionSmoothing.Paint(Labels, Palette: Found.Palette, Total: Width * Height)
        if Soft
        {
            try RegionSmoothing.Soften(&Made, Width: Width, Height: Height, Softness: Softness)
        }
        guard let Result = PixelBuffer.Image(Made, Width: Width, Height: Height) else
        {
            throw FilterException(Message: "Region Smoothing cannot make its image.")
        }
        return Result
    }

    /// The regions of an image: the region of every pixel, and the color of each region.
    struct Labelled: Sendable
    {
        /// The region of every pixel, row by row.
        let Labels: [UInt8]
        /// The color of each region, as 8-bit premultiplied RGBA.
        let Palette: [[UInt8]]
    }

    /// Finds the regions: each color is one, or, if there are more than `MaxRegions` colors, the image is reduced to `Colors` colors
    /// first.
    /// - Parameter Pixels: 8-bit premultiplied RGBA.
    /// - Parameter Colors: How many colors a many-colored image is reduced to.
    static func Regions(Pixels: [UInt8], Width: Int, Height: Int, Colors: Int) -> Labelled
    {
        let Total = Width * Height
        var Index = [UInt32: UInt8]()
        var Palette = [[UInt8]]()
        var Labels = [UInt8](repeating: 0, count: Total)
        for Pixel in 0 ..< Total
        {
            let Base = Pixel * 4
            let Key = UInt32(Pixels[Base]) << 24 | UInt32(Pixels[Base + 1]) << 16 | UInt32(Pixels[Base + 2]) << 8 | UInt32(Pixels[Base + 3])
            if let Known = Index[Key]
            {
                Labels[Pixel] = Known
                continue
            }
            guard Palette.count < MaxRegions else
            {
                return Reduced(Pixels: Pixels, Width: Width, Height: Height, Colors: Colors)
            }
            Index[Key] = UInt8(Palette.count)
            Labels[Pixel] = UInt8(Palette.count)
            Palette.append(Array(Pixels[Base ..< Base + 4]))
        }
        return Labelled(Labels: Labels, Palette: Palette)
    }

    /// Reduces a many-colored image to a few colors with k-means (on red, green, blue and alpha), from an even sample of its pixels;
    /// every pixel then belongs to the nearest one.
    static func Reduced(Pixels: [UInt8], Width: Int, Height: Int, Colors: Int) -> Labelled
    {
        let Total = Width * Height
        let Stride = max(Total / SampleLimit, 1)
        var Points = [Float]()
        for Pixel in Swift.stride(from: 0, to: Total, by: Stride)
        {
            for Channel in 0 ..< 4
            {
                Points.append(Float(Pixels[Pixel * 4 + Channel]))
            }
        }
        let Found = KMeansClustering.Cluster(Points: Points, Dimensions: 4, K: Colors, Iterations: 10, Seed: 0)
        let Centers = Found.Centers
        let Count = Centers.count / 4
        var Labels = [UInt8](repeating: 0, count: Total)
        // The nearest center of every pixel. Photos repeat colors a lot, so the last answer is reused while the color stays the same.
        Pixels.withUnsafeBufferPointer
        {
            Source in
            Centers.withUnsafeBufferPointer
            {
                Center in
                Labels.withUnsafeMutableBufferPointer
                {
                    Label in
                    var LastKey = UInt32.max
                    var LastLabel: UInt8 = 0
                    for Pixel in 0 ..< Total
                    {
                        let Base = Pixel * 4
                        let Key = UInt32(Source[Base]) << 24 | UInt32(Source[Base + 1]) << 16 | UInt32(Source[Base + 2]) << 8 |
                            UInt32(Source[Base + 3])
                        if Key != LastKey
                        {
                            let R = Float(Source[Base])
                            let G = Float(Source[Base + 1])
                            let B = Float(Source[Base + 2])
                            let A = Float(Source[Base + 3])
                            var Best = 0
                            var BestDistance = Float.greatestFiniteMagnitude
                            for Cluster in 0 ..< Count
                            {
                                let C = Cluster * 4
                                let DR = R - Center[C]
                                let DG = G - Center[C + 1]
                                let DB = B - Center[C + 2]
                                let DA = A - Center[C + 3]
                                let Distance = DR * DR + DG * DG + DB * DB + DA * DA
                                if Distance < BestDistance
                                {
                                    BestDistance = Distance
                                    Best = Cluster
                                }
                            }
                            LastKey = Key
                            LastLabel = UInt8(Best)
                        }
                        Label[Pixel] = LastLabel
                    }
                }
            }
        }
        let Palette = (0 ..< Count).map
        {
            Cluster in
            // A center of premultiplied colors is itself a valid premultiplied color; rounding can only push a channel past alpha by one.
            let Alpha = UInt8(min(max(Centers[Cluster * 4 + 3].rounded(), 0), 255))
            return (0 ..< 3).map{UInt8(min(max(Centers[Cluster * 4 + $0].rounded(), 0), Float(Alpha)))} + [Alpha]
        }
        return Labelled(Labels: Labels, Palette: Palette)
    }

    /// Every pixel the exact color of its region, as 8-bit premultiplied RGBA.
    static func Paint(_ Labels: [UInt8], Palette: [[UInt8]], Total: Int) -> [UInt8]
    {
        var Made = [UInt8](repeating: 0, count: Total * 4)
        for Index in 0 ..< Total
        {
            let Color = Palette[Int(Labels[Index])]
            for Channel in 0 ..< 4
            {
                Made[Index * 4 + Channel] = Color[Channel]
            }
        }
        return Made
    }

    /// Soft edges: a small bell-shaped blur of the finished regions. Inside a region every pixel is the same color, so the blur
    /// changes nothing there; only pixels within about `Softness` of a boundary blend the colors on either side. The colors are
    /// premultiplied, so transparency blends too.
    /// - Parameter Pixels: 8-bit premultiplied RGBA, blurred in place.
    /// - Parameter Softness: About how wide the blend across a boundary is, in pixels.
    /// - Throws: `FilterException` if the blur fails.
    static func Soften(_ Pixels: inout [UInt8], Width: Int, Height: Int, Softness: Double) throws
    {
        // A bell curve spreads from 10% to 90% over about 2.56 of its standard deviations.
        let Spread = max(Softness / 2.56, 0.2)
        let Reach = max(Int((Spread * 3).rounded(.up)), 1)
        var Kernel = (-Reach ... Reach).map{Float(exp(-Double($0 * $0) / (2 * Spread * Spread)))}
        let Sum = Kernel.reduce(0, +)
        Kernel = Kernel.map{$0 / Sum}
        var Blurred = [UInt8](repeating: 0, count: Pixels.count)
        let Status = Pixels.withUnsafeMutableBytes
        {
            From in
            Blurred.withUnsafeMutableBytes
            {
                To in
                var Source = vImage_Buffer(data: From.baseAddress, height: vImagePixelCount(Height), width: vImagePixelCount(Width),
                                           rowBytes: Width * 4)
                var Destination = vImage_Buffer(data: To.baseAddress, height: vImagePixelCount(Height), width: vImagePixelCount(Width),
                                                rowBytes: Width * 4)
                return vImageSepConvolve_ARGB8888(&Source, &Destination, nil, 0, 0, Kernel, UInt32(Kernel.count), Kernel,
                                                  UInt32(Kernel.count), 0, nil, vImage_Flags(kvImageEdgeExtend))
            }
        }
        guard Status == kvImageNoError else
        {
            throw FilterException(Message: "Region Smoothing could not soften the edges (\(Status)).")
        }
        Pixels = Blurred
    }

    /// The width of each of the three box blurs for a smoothing amount: odd, and at least 3.
    static func BoxWidth(Amount: Int) -> Int
    {
        max(Amount | 1, 3)
    }

    /// One pass of smoothing: every pixel takes the region with the most weight around it.
    /// - Parameter Labels: The region of every pixel.
    /// - Parameter Count: How many regions there are.
    /// - Parameter Amount: The smoothing size in pixels.
    /// - Returns: The region of every pixel after smoothing.
    /// - Throws: `CancellationError` if the work is no longer wanted, or `FilterException` if a blur fails.
    static func Smooth(Labels: [UInt8], Count: Int, Width: Int, Height: Int, Amount: Int) throws -> [UInt8]
    {
        let Total = Width * Height
        // Three box blurs of this width are close to a bell-shaped blur whose spread grows with the amount.
        let Box = UInt32(BoxWidth(Amount: Amount))
        var Map = [UInt8](repeating: 0, count: Total)
        var Spare = [UInt8](repeating: 0, count: Total)
        var Best = [UInt8](repeating: 0, count: Total)
        var Own = [UInt8](repeating: 0, count: Total)
        var Chosen = Labels
        for Region in 0 ..< Count
        {
            try Task.checkCancellation()
            let Label = UInt8(Region)
            Labels.withUnsafeBufferPointer
            {
                From in
                Map.withUnsafeMutableBufferPointer
                {
                    To in
                    for Pixel in 0 ..< Total
                    {
                        To[Pixel] = From[Pixel] == Label ? 255 : 0
                    }
                }
            }
            try Blur(&Map, Spare: &Spare, Width: Width, Height: Height, BoxWidth: Box)
            Labels.withUnsafeBufferPointer
            {
                Region in
                Map.withUnsafeBufferPointer
                {
                    Weights in
                    Best.withUnsafeMutableBufferPointer
                    {
                        Most in
                        Own.withUnsafeMutableBufferPointer
                        {
                            Mine in
                            Chosen.withUnsafeMutableBufferPointer
                            {
                                Winner in
                                for Pixel in 0 ..< Total
                                {
                                    let Weight = Weights[Pixel]
                                    if Weight > Most[Pixel]
                                    {
                                        Most[Pixel] = Weight
                                        Winner[Pixel] = Label
                                    }
                                    if Region[Pixel] == Label
                                    {
                                        Mine[Pixel] = Weight
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        // A pixel whose own region ties for the most keeps it.
        for Pixel in 0 ..< Total where Own[Pixel] >= Best[Pixel]
        {
            Chosen[Pixel] = Labels[Pixel]
        }
        return Chosen
    }

    /// Blurs an 8-bit map in place with three box blurs, which together are close to a bell-shaped blur. Edges are extended, so a
    /// region at the edge of the image is not eaten away.
    private static func Blur(_ Map: inout [UInt8], Spare: inout [UInt8], Width: Int, Height: Int, BoxWidth: UInt32) throws
    {
        for _ in 0 ..< 3
        {
            let Status = Map.withUnsafeMutableBytes
            {
                From in
                Spare.withUnsafeMutableBytes
                {
                    To in
                    var Source = vImage_Buffer(data: From.baseAddress, height: vImagePixelCount(Height), width: vImagePixelCount(Width),
                                               rowBytes: Width)
                    var Destination = vImage_Buffer(data: To.baseAddress, height: vImagePixelCount(Height),
                                                    width: vImagePixelCount(Width), rowBytes: Width)
                    return vImageBoxConvolve_Planar8(&Source, &Destination, nil, 0, 0, BoxWidth, BoxWidth, 0,
                                                     vImage_Flags(kvImageEdgeExtend))
                }
            }
            guard Status == kvImageNoError else
            {
                throw FilterException(Message: "Region Smoothing could not blur the image (\(Status)).")
            }
            swap(&Map, &Spare)
        }
    }
}
