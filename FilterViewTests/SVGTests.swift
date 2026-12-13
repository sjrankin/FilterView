//
//  SVGTests.swift
//  FilterViewTests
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

import Testing
import Foundation
import CoreGraphics
@testable import FilterView

/// Reading SVG files, and turning pictures into SVG. Most tests trace a picture, draw the SVG back with the system's SVG renderer,
/// and compare the two.
struct SVGTests
{
    private static let Red: [UInt8] = [220, 30, 30, 255]
    private static let Blue: [UInt8] = [30, 60, 220, 255]
    private static let Green: [UInt8] = [40, 200, 70, 255]
    private static let Clear: [UInt8] = [0, 0, 0, 0]

    private func Paint(Width: Int, Height: Int, _ Color: (Int, Int) -> [UInt8]) -> CGImage
    {
        var Pixels = [UInt8]()
        for Y in 0 ..< Height
        {
            for X in 0 ..< Width
            {
                Pixels.append(contentsOf: Color(X, Y))
            }
        }
        return PixelBuffer.Image(Pixels, Width: Width, Height: Height)!
    }

    private func Colors(_ Image: CGImage) -> [[UInt8]]
    {
        let Pixels = PixelBuffer.Bytes(Image, Width: Image.width, Height: Image.height)!
        return stride(from: 0, to: Pixels.count, by: 4).map{Array(Pixels[$0 ..< $0 + 4])}
    }

    /// A red picture with a blue disc, and a green square with a red hole in it.
    private func Scene() -> CGImage
    {
        Paint(Width: 120, Height: 80)
        {
            X, Y in
            let DX = Double(X) - 35.5
            let DY = Double(Y) - 40.5
            if DX * DX + DY * DY < 22 * 22 { return Self.Blue }
            if (70 ..< 110).contains(X) && (20 ..< 60).contains(Y)
            {
                return (82 ..< 98).contains(X) && (32 ..< 48).contains(Y) ? Self.Red : Self.Green
            }
            return Self.Red
        }
    }

    /// The share of pixels whose colors are within `Tolerance` of each other, channel by channel.
    private func Agreement(_ A: [[UInt8]], _ B: [[UInt8]], Tolerance: Int = 12) -> Double
    {
        let Same = zip(A, B).filter{zip($0, $1).allSatisfy{abs(Int($0) - Int($1)) <= Tolerance}}.count
        return Double(Same) / Double(A.count)
    }

    /// The same, but only over the pixels of `Original` that are not next to a border between colors. Edges are drawn
    /// anti-aliased, so pixels on a border are blends that never match exactly; everywhere else should.
    private func InsideAgreement(_ Drawn: [[UInt8]], _ Original: [[UInt8]], Width: Int, Height: Int) -> Double
    {
        var Compared = 0
        var Same = 0
        for Y in 0 ..< Height
        {
            for X in 0 ..< Width
            {
                let Here = Original[Y * Width + X]
                let NearBorder = (-1 ... 1).contains
                {
                    DY in
                    (-1 ... 1).contains
                    {
                        DX in
                        let NX = X + DX
                        let NY = Y + DY
                        return NX >= 0 && NX < Width && NY >= 0 && NY < Height && Original[NY * Width + NX] != Here
                    }
                }
                guard !NearBorder else
                {
                    continue
                }
                Compared += 1
                if zip(Drawn[Y * Width + X], Here).allSatisfy({abs(Int($0) - Int($1)) <= 2})
                {
                    Same += 1
                }
            }
        }
        return Double(Same) / Double(max(Compared, 1))
    }

    /// Traces a picture and draws the SVG back at the picture's size.
    private func RoundTrip(_ Image: CGImage, _ Settings: SVGTraceSettings) throws -> (SVG: String, Drawn: CGImage)
    {
        let Text = try SVGTracer.SVG(from: Image, Settings: Settings)
        let Drawn = try #require(SVGImageLoader.Render(Data(Text.utf8), LongestSide: max(Image.width, Image.height)))
        #expect(Drawn.width == Image.width && Drawn.height == Image.height)
        return (Text, Drawn)
    }

    // MARK: Reading

    @Test func AnSVGIsDrawnAtTheSizeAskedFor() throws
    {
        let Text = """
        <svg xmlns="http://www.w3.org/2000/svg" width="40" height="20" viewBox="0 0 40 20">
        <rect width="20" height="20" fill="#ff0000"/><rect x="20" width="20" height="10" fill="#0000ff"/></svg>
        """
        let Drawn = try #require(SVGImageLoader.Render(Data(Text.utf8), LongestSide: 400))
        #expect(Drawn.width == 400 && Drawn.height == 200)
        let Pixels = Colors(Drawn)
        #expect(Pixels[100 * 400 + 100] == [255, 0, 0, 255], "red on the left")
        #expect(Pixels[50 * 400 + 300] == [0, 0, 255, 255], "blue at the top right")
        #expect(Pixels[150 * 400 + 300][3] == 0, "transparent where nothing is drawn")
        #expect(SVGImageLoader.Render(Data("not an svg".utf8)) == nil)
    }

    @Test func AnSVGFileLoadsLikeAnyImage() throws
    {
        let Folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: Folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: Folder) }
        let File = Folder.appending(path: "Drawing.svg")
        try Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"30\" height=\"60\"><circle cx=\"15\" cy=\"30\" r=\"15\" fill=\"#0f0\"/></svg>".utf8)
            .write(to: File)
        #expect(SVGImageLoader.IsSVG(File) && !SVGImageLoader.IsSVG(Folder.appending(path: "Photo.png")))
        let Loaded = try #require(ImageUtility.LoadImage(from: File, MaxPixelSize: 300))
        #expect(Loaded.height == 300 && Loaded.width == 150, "drawn at its own shape, \(Loaded.width) x \(Loaded.height)")
    }

    // MARK: Writing

    @Test func FlatShapesMatchThePicture() throws
    {
        var Settings = SVGTraceSettings()
        Settings.Smoothness = 0
        Settings.Curves = false
        let (Text, Drawn) = try RoundTrip(Scene(), Settings)
        let Agreed = InsideAgreement(Colors(Drawn), Colors(Scene()), Width: 120, Height: 80)
        print("flat shapes: \(Text.utf8.count) bytes, \(Int(Agreed * 1000) / 10)% of pixels away from borders agree")
        #expect(Agreed > 0.995)
        #expect(Agreement(Colors(Drawn), Colors(Scene())) > 0.95, "and most of the border pixels too")
        #expect(Text.contains("fill-rule=\"evenodd\""))
        // The red hole in the green square is red again, not green.
        #expect(Colors(Drawn)[40 * 120 + 90] == Self.Red)
    }

    @Test func CurvedShapesStillMatchClosely() throws
    {
        let (Text, Drawn) = try RoundTrip(Scene(), SVGTraceSettings())
        let Agreed = InsideAgreement(Colors(Drawn), Colors(Scene()), Width: 120, Height: 80)
        print("curved shapes: \(Text.utf8.count) bytes, \(Int(Agreed * 1000) / 10)% of pixels away from borders agree")
        #expect(Agreed > 0.98)
        // The square keeps its corners: the pixel just inside its top left corner is still green.
        #expect(Colors(Drawn)[21 * 120 + 71] == Self.Green)
        #expect(Text.contains("C"), "drawn with curves")
    }

    @Test func TransparentPartsStayTransparent() throws
    {
        let Image = Paint(Width: 60, Height: 40) { X, _ in X < 30 ? Self.Clear : Self.Blue }
        var Settings = SVGTraceSettings()
        Settings.Smoothness = 0
        let (Text, Drawn) = try RoundTrip(Image, Settings)
        #expect(!Text.contains("<rect"), "no background under a transparent part")
        #expect(Colors(Drawn)[20 * 60 + 10][3] == 0 && Colors(Drawn)[20 * 60 + 50] == Self.Blue)
    }

    @Test func PixelExactIsExact() throws
    {
        let Image = Paint(Width: 24, Height: 16) { X, Y in [UInt8(X * 10), UInt8(Y * 15), UInt8((X * Y) % 256), 255] }
        var Settings = SVGTraceSettings()
        Settings.Style = .Pixels
        let (Text, Drawn) = try RoundTrip(Image, Settings)
        #expect(Agreement(Colors(Drawn), Colors(Image), Tolerance: 2) > 0.99)
        #expect(Text.contains("crispEdges"))
    }

    @Test func PixelExactHasNoSeamsWhenDrawnLarger() throws
    {
        // Every pixel a different color, so no runs merge: the worst case.
        let Image = Paint(Width: 30, Height: 30) { X, Y in [UInt8(X * 8), UInt8(Y * 8), 128, 255] }
        var Settings = SVGTraceSettings()
        Settings.Style = .Pixels
        let Text = try SVGTracer.SVG(from: Image, Settings: Settings)
        for Size in [97, 100, 313]
        {
            let Drawn = try #require(SVGImageLoader.Render(Data(Text.utf8), LongestSide: Size))
            let SeeThrough = Colors(Drawn).filter{$0[3] < 250}.count
            #expect(SeeThrough == 0, "\(SeeThrough) see-through pixels when drawn at \(Size)")
        }
        // Drawn at its own size it is still exact, the grown rectangles all hidden.
        let Same = try #require(SVGImageLoader.Render(Data(Text.utf8), LongestSide: 30))
        #expect(Agreement(Colors(Same), Colors(Image), Tolerance: 2) > 0.99)
    }

    @Test func LineArtDrawsTheBordersOnly() throws
    {
        var Settings = SVGTraceSettings()
        Settings.Style = .LineArt
        Settings.Smoothness = 0
        Settings.LineWidth = 2
        let (Text, Drawn) = try RoundTrip(Scene(), Settings)
        let Pixels = Colors(Drawn)
        #expect(Pixels[40 * 120 + 70][0] < 100, "a line where the red meets the green square")
        #expect(Pixels[10 * 120 + 60] == [255, 255, 255, 255], "white away from the borders")
        #expect(Pixels[0][0] == 255 && Pixels[79 * 120 + 119][0] == 255, "no frame around the picture")
        #expect(Text.components(separatedBy: "<path").count == 2, "one path holds every line")
    }

    @Test func DetailLimitsTheTracingButNotTheSize() throws
    {
        var Settings = SVGTraceSettings()
        Settings.Detail = 60
        let Text = try SVGTracer.SVG(from: Scene(), Settings: Settings)
        #expect(Text.contains("width=\"120\" height=\"80\" viewBox=\"0 0 60 40\""))
    }

    @Test func ColorsAreWrittenAsTheyLook()
    {
        #expect(SVGTracer.Hex([255, 128, 0, 255]) == "#ff8000")
        // Premultiplied half-transparent red is still full red.
        #expect(SVGTracer.Hex([128, 0, 0, 128]) == "#ff0000")
        #expect(SVGContours.Number(3) == "3" && SVGContours.Number(2.25) == "2.3" && SVGContours.Number(-0.04) == "0")
    }
}
