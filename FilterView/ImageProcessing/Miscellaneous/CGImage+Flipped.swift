//
//  CGImage+Flipped.swift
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

nonisolated extension CGImage
{
    /// A copy with left and right, or top and bottom, exchanged.
    /// - Returns: `nil` if the copy cannot be made.
    func Flipped(Horizontally: Bool = false, Vertically: Bool = false) -> CGImage?
    {
        guard Horizontally || Vertically else
        {
            return self
        }
        guard let Context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else
        {
            return nil
        }
        Context.translateBy(x: Horizontally ? CGFloat(width) : 0, y: Vertically ? CGFloat(height) : 0)
        Context.scaleBy(x: Horizontally ? -1 : 1, y: Vertically ? -1 : 1)
        Context.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        return Context.makeImage()
    }
}
