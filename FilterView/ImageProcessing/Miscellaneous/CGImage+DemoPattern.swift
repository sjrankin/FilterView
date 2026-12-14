//
//  CGImage+DemoPattern.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/13/26.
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

import CoreGraphics
import Foundation

nonisolated extension CGImage
{
    /// A colorful gradient with a bright disc, to try filters on. The same as BumpCamG's demo pattern.
    static func DemoPattern(Width: Int = 1280, Height: Int = 720) -> CGImage?
    {
        Drawn(Width: Width, Height: Height)
        {
            X, Y in
            let U = Double(X) / Double(Width)
            let V = Double(Y) / Double(Height)
            var Color = SIMD3(0.5 + 0.5 * sin(U * 7 + V * 3),
                              0.5 + 0.5 * sin(U * 4 - V * 6 + 2),
                              0.5 + 0.5 * sin(U * 2 + V * 9 + 4))
            // The disc, with a soft edge.
            let Distance = hypot(U - 0.5, (V - 0.5) * 0.5625)
            let Edge = min(max((Distance - 0.18) / 0.02, 0), 1)
            let Disc = 1 - Edge * Edge * (3 - 2 * Edge)
            Color += (SIMD3(repeating: 1) - Color) * Disc
            return Color
        }
    }

    /// An opaque sRGB picture made one pixel at a time.
    /// - Parameter Color: The color of the pixel at a column and a row, with channels from 0 to 1. Row 0 is the top.
    static func Drawn(Width: Int, Height: Int, Color: (_ X: Int, _ Y: Int) -> SIMD3<Double>) -> CGImage?
    {
        var Bytes = [UInt8](repeating: 255, count: Width * Height * 4)
        for Y in 0 ..< Height
        {
            for X in 0 ..< Width
            {
                let Pixel = Color(X, Y)
                let Start = (Y * Width + X) * 4
                Bytes[Start] = UInt8((Pixel.x * 255).rounded())
                Bytes[Start + 1] = UInt8((Pixel.y * 255).rounded())
                Bytes[Start + 2] = UInt8((Pixel.z * 255).rounded())
            }
        }
        guard let Provider = CGDataProvider(data: Data(Bytes) as CFData),
              let Space = CGColorSpace(name: CGColorSpace.sRGB) else
        {
            return nil
        }
        return CGImage(width: Width, height: Height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Width * 4, space: Space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: Provider, decode: nil,
                       shouldInterpolate: false, intent: .defaultIntent)
    }
}
