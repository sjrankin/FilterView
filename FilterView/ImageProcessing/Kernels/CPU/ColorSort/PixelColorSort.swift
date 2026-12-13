//
//  PixelColorSort.swift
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

import Foundation
import CoreGraphics

/// Puts every pixel of the image in order of its hue, saturation, or brightness, filling the image left to right, top to bottom.
struct PixelColorSort: ImageFilter
{
    static let FilterName = "Pixel Color Sort"

    var FilterType: ImageFilterTypes
    {
        .CPU
    }

    /// Sorts the pixels of the image.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: "SORTBY" and "ORDER": see `ColorSorter.init(Options:)`.
    /// - Returns: Processed image, the same size.
    /// - Throws: Throws exceptions on error.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try ColorSorter(Options: Options).Sort(Input, UnitWidth: 1, UnitHeight: 1)
    }
}
