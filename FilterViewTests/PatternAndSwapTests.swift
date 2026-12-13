//
//  PatternAndSwapTests.swift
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

import Testing
import Foundation
import CoreGraphics
@testable import FilterView

/// The lines, checkerboard, and Channel Swap 2 filters.
@MainActor
struct PatternAndSwapTests
{
    private let Source = [51, 102, 153, 255]

    private func Pixel(_ Image: CGImage, _ X: Int, _ Y: Int) -> [Int]
    {
        let Context = CGContext(data: nil, width: Image.width, height: Image.height, bitsPerComponent: 8, bytesPerRow: Image.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        Context.draw(Image, in: CGRect(x: 0, y: 0, width: Image.width, height: Image.height))
        let Bytes = Context.data!.assumingMemoryBound(to: UInt8.self)
        let Start = Y * Context.bytesPerRow + X * 4
        return (0 ..< 4).map{Int(Bytes[Start + $0])}
    }

    /// A solid image in sRGB, so no color conversion changes the values.
    private func Solid() -> CGImage
    {
        let Context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        Context.setFillColor(CGColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 1))
        Context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        return Context.makeImage()!
    }

    private func Run(_ Filter: String, _ Options: [String: String]) async throws -> CGImage
    {
        try await FilterServer().Run(Filter: Filter, With: Solid(), Options)
    }

    @Test func VerticalLinesRunDownTheImage() async throws
    {
        let Result = try await Run(MetalLines.FilterName, ["THICKNESS": "1", "GAP": "1", "COLOR": "FF0000FF"])
        #expect(Pixel(Result, 0, 3) == [255, 0, 0, 255])
        #expect(Pixel(Result, 1, 0) == Source)
    }

    @Test func HorizontalClearLinesCutHoles() async throws
    {
        let Result = try await Run(MetalLines.FilterName,
                                   ["ORIENTATION": "HORIZONTAL", "THICKNESS": "1", "GAP": "1", "COLOR": "FF000000"])
        #expect(Pixel(Result, 3, 0) == [0, 0, 0, 0])
        #expect(Pixel(Result, 0, 1) == Source)
    }

    @Test func BlendingShowsTheImageThroughTheColor() async throws
    {
        let Clear = try await Run(MetalLines.FilterName, ["THICKNESS": "1", "GAP": "1", "COLOR": "00000000", "BLEND": "true"])
        #expect(Pixel(Clear, 0, 0) == Source)
        // Half-transparent black darkens the image and leaves it opaque.
        let Half = try await Run(MetalCheckerboard.FilterName, ["SIZE": "2", "COLOR": "00000080", "BLEND": "true"])
        let Shaded = Pixel(Half, 0, 0)
        #expect(zip(Shaded, [25, 51, 76, 255]).allSatisfy{abs($0 - $1) <= 1})
        #expect(Pixel(Half, 2, 0) == Source)
    }

    @Test func PatternsCanShowTheInvertedImage() async throws
    {
        // Red in the top left pixel only, on blue, so where it turns up shows how the image was turned.
        let Context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        Context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        Context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        Context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        // CoreGraphics counts y from the bottom.
        Context.fill(CGRect(x: 0, y: 3, width: 1, height: 1))
        let Marked = Context.makeImage()!
        let Red = [255, 0, 0, 255]
        let Blue = [0, 0, 255, 255]
        for Filter in [MetalLines.FilterName, MetalCheckerboard.FilterName]
        {
            // Lines 1 wide with no gap, and one square as large as the image, both cover every pixel.
            let Result = try await FilterServer().Run(Filter: Filter, With: Marked,
                                                      ["FILL": "INVERTED", "THICKNESS": "1", "GAP": "0", "SIZE": "4"])
            #expect(Pixel(Result, 3, 3) == Red)
            #expect(Pixel(Result, 0, 0) == Blue)
            #expect(Pixel(Result, 3, 0) == Blue)
        }
    }

    @Test func CheckerboardAlternatesAndGraysTheRest() async throws
    {
        let Result = try await Run(MetalCheckerboard.FilterName, ["SIZE": "2", "COLOR": "00FF00FF", "GRAYSCALE": "true"])
        #expect(Pixel(Result, 0, 0) == [0, 255, 0, 255])
        #expect(Pixel(Result, 2, 2) == [0, 255, 0, 255])
        let Other = Pixel(Result, 2, 0)
        #expect(Other[0] == Other[1] && Other[1] == Other[2] && Other[3] == 255)
    }

    @Test func RGBChannelsCanBeRearrangedAndRepeated() async throws
    {
        let Rotated = try await Run(ChannelSwap2.FilterName, ["RED": "BLUE", "GREEN": "RED", "BLUE": "GREEN"])
        #expect(Pixel(Rotated, 0, 0) == [153, 51, 102, 255])
        let Repeated = try await Run(ChannelSwap2.FilterName, ["GREEN": "RED", "BLUE": "RED"])
        #expect(Pixel(Repeated, 0, 0) == [51, 51, 51, 255])
    }

    @Test func CMYKLeftAloneGivesTheSameColor() async throws
    {
        let Result = try await Run(ChannelSwap2.FilterName, ["MODE": "CMYK"])
        #expect(zip(Pixel(Result, 0, 0), Source).allSatisfy{abs($0 - $1) <= 1})
    }

    @Test func CMYKChannelsAreSwapped() async throws
    {
        // The source is cyan 2/3, magenta 1/3, yellow 0, black 0.4. Swapping cyan and yellow swaps red and blue.
        let Result = try await Run(ChannelSwap2.FilterName, ["MODE": "CMYK", "CYAN": "YELLOW", "YELLOW": "CYAN"])
        #expect(zip(Pixel(Result, 0, 0), [153, 102, 51, 255]).allSatisfy{abs($0 - $1) <= 1})
    }

    @Test func TheTreeOffersTheNewFilters() throws
    {
        let Tree = try #require(FilterTreeLoader.Current)
        let Names = Set(Tree.Leaves().compactMap{$0.Filter})
        #expect(Names.isSuperset(of: [MetalLines.FilterName, MetalCheckerboard.FilterName, ChannelSwap2.FilterName]))
        #expect(FilterTreeLoader.MissingFilters(in: Tree, Server: FilterServer()).isEmpty)
    }
}
