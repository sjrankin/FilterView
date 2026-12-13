//
//  BlockColorSort.swift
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

/// Cuts the image into square blocks and puts the blocks in order of their dominant hue, saturation, or brightness.
struct BlockColorSort: ImageFilter
{
    static let FilterName = "Block Color Sort"

    var FilterType: ImageFilterTypes
    {
        .CPU
    }

    /// Sorts the blocks of the image.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values use the defaults.
    ///   - "SIZE": Width and height of a block in pixels, at least 2. Default is 16.
    ///   - "SORTBY", "ORDER", and "EDGES": See `ColorSorter.init(Options:)`.
    /// - Returns: Processed image, the same size unless leftover edges are cropped off.
    /// - Throws: Throws exceptions on error.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        let Size = Int(min(max(FilterOptionValues.Number(Options, "SIZE", Default: 16), 2), 10_000))
        return try ColorSorter(Options: Options).Sort(Input, UnitWidth: Size, UnitHeight: Size)
    }
}
