//
//  SVGImageLoader.swift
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
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

/// Renders SVG files into images, so an SVG can be loaded like any other picture and filtered. macOS draws SVG itself (gradients,
/// transforms, text and all); iOS has no public way to draw an SVG file, so there an SVG cannot be loaded.
///
/// The SVG is drawn so its longest side is the size the user chose in Settings (`RenderSizeKey`), keeping its shape and any
/// transparency.
nonisolated enum SVGImageLoader
{
    /// The `UserDefaults` key of the longest side, in pixels, an SVG is drawn at when loaded. Read here directly, as loading is done
    /// away from the main thread; `AppSettings` writes it.
    static let RenderSizeKey = "Settings.SVGRenderSize"
    /// The longest side an SVG is drawn at until the user chooses.
    static let DefaultRenderSize = 2048
    /// The smallest and largest sizes that can be chosen.
    static let RenderSizes = 256 ... 8192

    /// The longest side an SVG is drawn at, from Settings.
    static var RenderSize: Int
    {
        let Saved = UserDefaults.standard.integer(forKey: RenderSizeKey)
        return Saved == 0 ? DefaultRenderSize : min(max(Saved, RenderSizes.lowerBound), RenderSizes.upperBound)
    }

    /// True if a file is an SVG, by its extension.
    static func IsSVG(_ URL: URL) -> Bool
    {
        UTType(filenameExtension: URL.pathExtension)?.conforms(to: .svg) ?? false
    }

    /// True if SVG files can be drawn on this device.
    static var IsAvailable: Bool
    {
        #if os(macOS)
        return true
        #else
        return false
        #endif
    }

    /// Draws an SVG file.
    /// - Parameter URL: The file. The caller looks after security-scoped access.
    /// - Parameter LongestSide: The longest side of the image, in pixels. `nil` uses the size from Settings.
    /// - Returns: The image, or `nil` if the file cannot be read as SVG or SVG cannot be drawn here.
    static func Render(_ URL: URL, LongestSide: Int? = nil) -> CGImage?
    {
        guard let Contents = try? Data(contentsOf: URL) else
        {
            return nil
        }
        return Render(Contents, LongestSide: LongestSide)
    }

    /// Draws SVG text or data.
    /// - Parameter Contents: The SVG document.
    /// - Parameter LongestSide: The longest side of the image, in pixels. `nil` uses the size from Settings.
    /// - Returns: The image, or `nil` if the data is not SVG that can be drawn here.
    static func Render(_ Contents: Data, LongestSide: Int? = nil) -> CGImage?
    {
        #if os(macOS)
        guard let Picture = NSImage(data: Contents),
              Picture.size.width > 0, Picture.size.height > 0 else
        {
            return nil
        }
        let Longest = Double(LongestSide ?? RenderSize)
        let Scale = Longest / max(Picture.size.width, Picture.size.height)
        let Width = max(Int((Picture.size.width * Scale).rounded()), 1)
        let Height = max(Int((Picture.size.height * Scale).rounded()), 1)
        guard let Context = CGContext(data: nil, width: Width, height: Height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else
        {
            return nil
        }
        // Drawn by AppKit into a bitmap context of our own: the SVG is drawn afresh at this size, not scaled up from a small picture.
        let Graphics = NSGraphicsContext(cgContext: Context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = Graphics
        Picture.draw(in: NSRect(x: 0, y: 0, width: Width, height: Height), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return Context.makeImage()
        #else
        return nil
        #endif
    }
}
