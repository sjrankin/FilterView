//
//  SVGTraceSettings.swift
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

/// How a picture is turned into SVG by `SVGTracer`.
nonisolated struct SVGTraceSettings: Equatable, Sendable
{
    /// The kinds of SVG a picture can become.
    enum Styles: String, CaseIterable, Identifiable, Sendable
    {
        /// A few flat colors, each traced as filled shapes. Small files that scale cleanly; looks like a poster or vector art.
        case Shapes
        /// The borders between the color regions, drawn as lines on a plain background, like a pen drawing.
        case LineArt
        /// Every run of same-colored pixels as a rectangle. Looks the same as the picture, but files are large and do not scale smoothly.
        case Pixels

        var id: String
        {
            rawValue
        }

        /// The name shown to the user.
        var Title: String
        {
            switch self
            {
                case .Shapes: return "Flat Color Shapes"
                case .LineArt: return "Line Art"
                case .Pixels: return "Pixel-Exact"
            }
        }
    }

    var Style = Styles.Shapes
    /// For shapes and line art: how many colors a picture with many colors is reduced to, 2 to 32. A picture with only a few colors
    /// (64 or fewer) keeps them.
    var Colors = 8
    /// For shapes and line art: how much the regions are smoothed first, in pixels (0 for none). Removes specks and jagged edges.
    var Smoothness = 3
    /// For shapes and line art: true to draw the outlines as smooth curves, false as straight-sided polygons.
    var Curves = true
    /// The longest side, in pixels, the picture is traced at. Larger is more detailed and makes larger files; the SVG keeps the
    /// picture's own size either way.
    var Detail = 1024
    /// For line art: the width of the lines, in pixels of the picture.
    var LineWidth = 1.5
    /// For line art: true for a transparent background, false for white.
    var TransparentBackground = false
}
