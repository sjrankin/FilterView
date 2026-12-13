//
//  SVGTracer.swift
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

/// Turns a picture into an SVG document, in one of the styles of `SVGTraceSettings.Styles`.
///
/// The picture is traced at no more than `Detail` pixels on its longest side; the SVG keeps the picture's own size (its `viewBox` is
/// the traced size, so it is scaled up to fit). Colors are written as they look, not premultiplied, with their opacity where they
/// are partly transparent.
nonisolated enum SVGTracer
{
    /// How far a traced outline may move from the pixel edges when its stair steps are straightened, in pixels.
    static let Tolerance = 0.75

    /// Traces a picture.
    /// - Parameter Image: The picture.
    /// - Parameter Settings: The style and its settings.
    /// - Returns: The SVG document, as text.
    /// - Throws: `FilterException` if the picture cannot be read, or `CancellationError` if the work is no longer wanted.
    static func SVG(from Image: CGImage, Settings: SVGTraceSettings) throws -> String
    {
        let Scale = min(1, Double(max(Settings.Detail, 16)) / Double(max(Image.width, Image.height)))
        let Width = max(Int((Double(Image.width) * Scale).rounded()), 1)
        let Height = max(Int((Double(Image.height) * Scale).rounded()), 1)
        guard let Pixels = PixelBuffer.Bytes(Image, Width: Width, Height: Height) else
        {
            throw FilterException(Message: "The picture cannot be read to make an SVG.")
        }
        var Body: [String]
        switch Settings.Style
        {
            case .Shapes:
                Body = try Shapes(Pixels, Width: Width, Height: Height, Settings: Settings)

            case .LineArt:
                // Line widths are given in pixels of the picture, and the drawing is scaled up from the traced size.
                Body = try LineArt(Pixels, Width: Width, Height: Height, Settings: Settings, LineWidth: Settings.LineWidth * Scale)

            case .Pixels:
                Body = try PixelRuns(Pixels, Width: Width, Height: Height)
        }
        let Crisp = Settings.Style == .Pixels ? " shape-rendering=\"crispEdges\"" : ""
        Body.insert("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(Image.width)\" height=\"\(Image.height)\" " +
                    "viewBox=\"0 0 \(Width) \(Height)\"\(Crisp)>", at: 0)
        Body.insert("<?xml version=\"1.0\" encoding=\"UTF-8\"?>", at: 0)
        Body.append("</svg>")
        return Body.joined(separator: "\n") + "\n"
    }

    /// The regions of the picture for shapes and line art: a few colors, smoothed.
    private static func Regions(_ Pixels: [UInt8], Width: Int, Height: Int,
                                Settings: SVGTraceSettings) throws -> (Labels: [UInt8], Palette: [[UInt8]])
    {
        let Found = RegionSmoothing.Regions(Pixels: Pixels, Width: Width, Height: Height, Colors: min(max(Settings.Colors, 2), 32))
        var Labels = Found.Labels
        if Settings.Smoothness > 0 && Found.Palette.count > 1
        {
            Labels = try RegionSmoothing.Smooth(Labels: Labels, Count: Found.Palette.count, Width: Width, Height: Height,
                                                Amount: min(Settings.Smoothness, 50))
        }
        return (Labels, Found.Palette)
    }

    /// Flat color shapes: the largest region is the background, and every other region a filled shape over it (each region one
    /// path, its holes cut out by the even-odd rule). A thin edge of the shape's own color covers the hairline gaps that would
    /// otherwise show where two straightened outlines meet.
    private static func Shapes(_ Pixels: [UInt8], Width: Int, Height: Int, Settings: SVGTraceSettings) throws -> [String]
    {
        let (Labels, Palette) = try Regions(Pixels, Width: Width, Height: Height, Settings: Settings)
        var Areas = [Int](repeating: 0, count: Palette.count)
        for Label in Labels
        {
            Areas[Int(Label)] += 1
        }
        let Order = Palette.indices.filter{Areas[$0] > 0}.sorted{Areas[$0] > Areas[$1]}
        var Body = [String]()
        var Shapes = Order[...]
        // The largest region is a plain rectangle under everything, unless some region is see-through, which it would show through.
        if let Largest = Order.first,
           !Order.contains(where: {Palette[$0][3] < 255})
        {
            Body.append("<rect width=\"\(Width)\" height=\"\(Height)\" fill=\"\(Hex(Palette[Largest]))\"/>")
            Shapes = Order.dropFirst()
        }
        for Label in Shapes
        {
            try Task.checkCancellation()
            let Color = Palette[Label]
            guard Color[3] > 0 else
            {
                continue
            }
            let Inside = Labels.map{Int($0) == Label}
            let Outlines = SVGContours.Areas(Inside: Inside, Width: Width, Height: Height)
            let Data = Outlines.map{SVGContours.PathData(SVGContours.Simplified($0, Tolerance: Tolerance), Curves: Settings.Curves)}
                .filter{!$0.isEmpty}
                .joined()
            guard !Data.isEmpty else
            {
                continue
            }
            let Fill = Hex(Color)
            let Edge = Color[3] == 255 ? " stroke=\"\(Fill)\" stroke-width=\"0.6\" stroke-linejoin=\"round\"" : ""
            Body.append("<path fill=\"\(Fill)\"\(Opacity(Color, "fill-opacity")) fill-rule=\"evenodd\"\(Edge) d=\"\(Data)\"/>")
        }
        return Body
    }

    /// Line art: every border between regions, once, as a black line on white (or on nothing).
    private static func LineArt(_ Pixels: [UInt8], Width: Int, Height: Int, Settings: SVGTraceSettings,
                                LineWidth: Double) throws -> [String]
    {
        let (Labels, _) = try Regions(Pixels, Width: Width, Height: Height, Settings: Settings)
        try Task.checkCancellation()
        let Lines = SVGContours.Borders(Labels: Labels, Width: Width, Height: Height)
        let Data = Lines.map{SVGContours.PathData(SVGContours.Simplified($0, Tolerance: Tolerance), Curves: Settings.Curves)}
            .filter{!$0.isEmpty}
            .joined()
        var Body = [String]()
        if !Settings.TransparentBackground
        {
            Body.append("<rect width=\"\(Width)\" height=\"\(Height)\" fill=\"#ffffff\"/>")
        }
        if !Data.isEmpty
        {
            Body.append("<path fill=\"none\" stroke=\"#000000\" stroke-width=\"\(SVGContours.Number(max(LineWidth, 0.1)))\" " +
                        "stroke-linecap=\"round\" stroke-linejoin=\"round\" d=\"\(Data)\"/>")
        }
        return Body
    }

    /// Pixel-exact: each row's runs of identical pixels as one-pixel-high rectangles, gathered into one path per color.
    ///
    /// Drawn larger than it was traced, rectangles that meet partway across a screen pixel each cover it only partly, and the two
    /// partial coverings do not add up to a solid pixel, so a faint see-through grid shows. So every rectangle is first drawn grown a
    /// pixel to the right and down, and the exact rectangles over that: wherever the exact ones leave a gap, a neighboring color
    /// shows instead of the background.
    private static func PixelRuns(_ Pixels: [UInt8], Width: Int, Height: Int) throws -> [String]
    {
        var Runs = [UInt32: String]()
        var Grown = [UInt32: String]()
        var Colors = [UInt32: [UInt8]]()
        var Order = [UInt32]()
        for Y in 0 ..< Height
        {
            if Y % 64 == 0
            {
                try Task.checkCancellation()
            }
            var X = 0
            while X < Width
            {
                let Base = (Y * Width + X) * 4
                let Key = UInt32(Pixels[Base]) << 24 | UInt32(Pixels[Base + 1]) << 16 | UInt32(Pixels[Base + 2]) << 8 |
                    UInt32(Pixels[Base + 3])
                var End = X + 1
                while End < Width && Pixels[(Y * Width + End) * 4 ..< (Y * Width + End) * 4 + 4].elementsEqual(Pixels[Base ..< Base + 4])
                {
                    End += 1
                }
                if Pixels[Base + 3] > 0
                {
                    if Runs[Key] == nil
                    {
                        Order.append(Key)
                        Colors[Key] = Array(Pixels[Base ..< Base + 4])
                    }
                    Runs[Key, default: ""] += "M\(X) \(Y)h\(End - X)v1h-\(End - X)z"
                    Grown[Key, default: ""] += "M\(X) \(Y)h\(End - X + 1)v2h-\(End - X + 1)z"
                }
                X = End
            }
        }
        // Only opaque colors are grown: a see-through color drawn twice where it overlaps would look darker there.
        let Under = Order.compactMap
        {
            Key -> String? in
            guard let Color = Colors[Key], Color[3] == 255, let Data = Grown[Key] else
            {
                return nil
            }
            return "<path fill=\"\(Hex(Color))\" d=\"\(Data)\"/>"
        }
        let Exact = Order.compactMap
        {
            Key -> String? in
            guard let Color = Colors[Key], let Data = Runs[Key] else
            {
                return nil
            }
            return "<path fill=\"\(Hex(Color))\"\(Opacity(Color, "fill-opacity")) d=\"\(Data)\"/>"
        }
        return (Under.isEmpty ? [] : ["<g>"] + Under + ["</g>"]) + Exact
    }

    /// A premultiplied color as it looks, `#rrggbb`.
    static func Hex(_ Color: [UInt8]) -> String
    {
        let Alpha = Double(Color[3])
        let Straight = (0 ..< 3).map{Alpha > 0 ? min(Int((Double(Color[$0]) * 255 / Alpha).rounded()), 255) : 0}
        let Digits = Array("0123456789abcdef")
        return "#" + Straight.map{String([Digits[$0 / 16], Digits[$0 % 16]])}.joined()
    }

    /// An opacity attribute for a partly transparent color, or nothing for an opaque one.
    private static func Opacity(_ Color: [UInt8], _ Attribute: String) -> String
    {
        guard Color[3] < 255 else
        {
            return ""
        }
        let Value = (Double(Color[3]) / 255 * 1000).rounded() / 1000
        return " \(Attribute)=\"\(Value)\""
    }
}
