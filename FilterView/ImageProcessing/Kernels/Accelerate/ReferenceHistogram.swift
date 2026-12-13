//
//  ReferenceHistogram.swift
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
import ImageIO

/// The color histogram of a reference image, kept as an option value (text) so it can be saved with a filter's options and in
/// pipelines, and used without the image file: the file can move or be deleted and the filter still works the same.
///
/// The text is the image's name, a `|`, then the red, green and blue histograms (256 levels each) as base64: each level's share as a
/// 16-bit number, the most common level of each channel being 65535. About 2 KB.
nonisolated enum ReferenceHistogram
{
    /// The longest side the image is measured at. A histogram does not need every pixel, and this keeps choosing an image quick.
    static let MeasureSize = 512

    /// A reference: the image's name and its histograms.
    struct Reference: Sendable, Equatable
    {
        /// The name of the image, to show the user which one was chosen.
        let Name: String
        /// Red, green and blue, 256 levels each, in proportion to how many pixels have each level.
        let Channels: [[Double]]
    }

    /// Measures an image's histograms and writes them as an option value.
    /// - Parameter Name: The image's name, shown to the user.
    /// - Parameter Image: The image. Fully transparent pixels are left out, since they have no color to match.
    /// - Returns: The option value, or `nil` if the image cannot be read or has no visible pixels.
    static func Value(Name: String, Image: CGImage) -> String?
    {
        let Scale = min(1, Double(MeasureSize) / Double(max(Image.width, Image.height)))
        let Width = max(Int((Double(Image.width) * Scale).rounded()), 1)
        let Height = max(Int((Double(Image.height) * Scale).rounded()), 1)
        guard let Pixels = PixelBuffer.Bytes(Image, Width: Width, Height: Height) else
        {
            return nil
        }
        var Counts = [[Double]](repeating: [Double](repeating: 0, count: 256), count: 3)
        for Pixel in Swift.stride(from: 0, to: Pixels.count, by: 4)
        {
            let Alpha = Double(Pixels[Pixel + 3])
            guard Alpha > 0 else
            {
                continue
            }
            for Channel in 0 ..< 3
            {
                let Level = min(Int((Double(Pixels[Pixel + Channel]) * 255 / Alpha).rounded()), 255)
                Counts[Channel][Level] += 1
            }
        }
        guard let Most = Counts.map({$0.max() ?? 0}).min(), Most > 0 else
        {
            return nil
        }
        var Bytes = [UInt8]()
        for Channel in Counts
        {
            let Peak = Channel.max() ?? 1
            for Count in Channel
            {
                // Any level that is used at all keeps at least 1, so rare levels are not lost.
                let Share = Count > 0 ? max(UInt16((Count / Peak * 65535).rounded()), 1) : 0
                Bytes.append(UInt8(Share & 0xFF))
                Bytes.append(UInt8(Share >> 8))
            }
        }
        let Clean = Name.replacing("|", with: "-")
        return Clean + "|" + Data(Bytes).base64EncodedString()
    }

    /// Reads an option value.
    /// - Returns: The reference, or `nil` if the value is empty or not a reference.
    static func Read(_ Value: String) -> Reference?
    {
        guard let Bar = Value.lastIndex(of: "|"),
              let Data = Data(base64Encoded: String(Value[Value.index(after: Bar)...])),
              Data.count == 3 * 256 * 2 else
        {
            return nil
        }
        let Bytes = [UInt8](Data)
        let Channels = (0 ..< 3).map
        {
            Channel in
            (0 ..< 256).map
            {
                Level -> Double in
                let At = (Channel * 256 + Level) * 2
                return Double(UInt16(Bytes[At]) | UInt16(Bytes[At + 1]) << 8)
            }
        }
        guard Channels.allSatisfy({$0.contains{$0 > 0}}) else
        {
            return nil
        }
        return Reference(Name: String(Value[..<Bar]), Channels: Channels)
    }

    /// Reads an image file the user chose and measures it, away from the main thread.
    /// - Parameter URL: The file, from a file picker (its security-scoped access is taken and given back here).
    /// - Returns: The option value, or `nil` if the file is not an image that can be read.
    @concurrent static func Load(_ URL: URL) async -> String?
    {
        let Granted = URL.startAccessingSecurityScopedResource()
        defer
        {
            if Granted
            {
                URL.stopAccessingSecurityScopedResource()
            }
        }
        // A small copy is plenty for a histogram, and much quicker to read than a full-size photo.
        let Settings: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                         kCGImageSourceCreateThumbnailWithTransform: true,
                                         kCGImageSourceThumbnailMaxPixelSize: MeasureSize * 2]
        guard let Source = CGImageSourceCreateWithURL(URL as CFURL, nil),
              let Image = CGImageSourceCreateThumbnailAtIndex(Source, 0, Settings as CFDictionary) else
        {
            return nil
        }
        return Value(Name: URL.lastPathComponent, Image: Image)
    }

    /// The name of the image an option value was made from, or `nil` if there is none.
    static func Name(_ Value: String) -> String?
    {
        Read(Value)?.Name
    }
}
