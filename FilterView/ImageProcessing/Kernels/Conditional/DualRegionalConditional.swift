//
//  DualRegionalConditional.swift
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

/// Like `RegionalConditional`, but with two filters: it cuts the image into regions of like attributes (brightness, hue, and so on),
/// then runs one filter on the regions whose attribute is above a value the user sets, and another on the regions at or below it.
/// Either filter can be "none", which leaves its regions as they were.
final class DualRegionalConditional: ImageFilter
{
    static let FilterName = "Dual Regional Conditional"

    /// The filter name that means "leave these regions as they are".
    static let NoFilter = "NONE"
    /// The prefix of options for the filter run above the value. Removed before they are passed on, so `"ABOVE_AMOUNT"` reaches it as
    /// `"AMOUNT"`.
    static let AbovePrefix = "ABOVE_"
    /// The prefix of options for the filter run at or below the value.
    static let BelowPrefix = "BELOW_"

    /// The server whose filters can be run. Set by the server when it registers this filter.
    weak var Server: FilterServer? = nil

    var FilterType: ImageFilterTypes
    {
        .Conditional
    }

    /// Runs one filter on the regions above the value and the other on the rest.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values use the defaults.
    ///   - "FILTERABOVE": The filter for regions whose mean attribute is above "VALUE", as registered in `FilterServer`, or `NONE` to
    ///   leave them as they are. Default is `NONE`.
    ///   - "FILTERBELOW": The filter for regions whose mean attribute is at or below "VALUE", or `NONE`. Default is `NONE`.
    ///   - "ATTRIBUTE": What the regions are made from: one of `RegionAttributes` (`BRIGHTNESS`, `HUE`, `SATURATION`, `RED`, `GREEN`,
    ///   `BLUE`). Default is `BRIGHTNESS`.
    ///   - "BANDS": How many steps the attribute is cut into, 2 to 16. Touching pixels in the same step make one region. Default is 8.
    ///   - "VALUE": The value that divides the regions, 0.0 to 1.0. Default is 0.5.
    ///   - "CLEARWHITE": `true` makes the white in either filter's result fully transparent. White in regions left as they are is not
    ///   touched. Default is `false`.
    ///   - "WHITETOLERANCE": How close to white counts as white, 0.0 to 1.0. Default is 0.1.
    ///   - Keys that start with `AbovePrefix` or `BelowPrefix`: options for that filter, with the prefix removed.
    /// - Returns: Processed image, the same size.
    /// - Throws: `FilterException` if a filter is this one (or the single-filter conditional), cannot be found, or if the image cannot
    /// be read.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try Task.checkCancellation()
        let Above = try Filter(Options, "FILTERABOVE")
        let Below = try Filter(Options, "FILTERBELOW")
        let Attribute = RegionAttributes(rawValue: FilterOptionValues.Text(Options, "ATTRIBUTE", Default: "BRIGHTNESS")) ?? .Brightness
        let Bands = Int(FilterOptionValues.Number(Options, "BANDS", Default: 8).rounded())
        let Threshold = Float(min(max(FilterOptionValues.Number(Options, "VALUE", Default: 0.5), 0), 1))
        let ClearWhite: Float? = FilterOptionValues.Flag(Options, "CLEARWHITE")
            ? Float(min(max(FilterOptionValues.Number(Options, "WHITETOLERANCE", Default: 0.1), 0), 1)) : nil

        let Width = Input.width
        let Height = Input.height
        guard let Original = PixelBuffer.Bytes(Input, Width: Width, Height: Height) else
        {
            throw FilterException(Message: "Dual Regional Conditional cannot read the image.")
        }
        let Regions = RegionFinder.Find(Pixels: Original, Width: Width, Height: Height, Attribute: Attribute, Bands: Bands)
        let IsAbove = Regions.Means.map{$0 > Threshold}
        // A filter is only run if it has regions to work on.
        let AboveMade = try await Run(Above, On: Input, Options: Inner(Options, DualRegionalConditional.AbovePrefix),
                                      Wanted: IsAbove.contains(true), Width: Width, Height: Height)
        let BelowMade = try await Run(Below, On: Input, Options: Inner(Options, DualRegionalConditional.BelowPrefix),
                                      Wanted: IsAbove.contains(false), Width: Width, Height: Height)
        let Combined = DualRegionalConditional.Combine(Original: Original, Above: AboveMade, Below: BelowMade, Regions: Regions,
                                                       IsAbove: IsAbove, ClearWhite: ClearWhite)
        guard let Output = PixelBuffer.Image(Combined, Width: Width, Height: Height) else
        {
            throw FilterException(Message: "Dual Regional Conditional cannot make its image.")
        }
        return Output
    }

    /// The filter an option names, or `nil` for none.
    /// - Throws: `FilterException` if it names a conditional filter, which cannot be run inside this one, or a filter that cannot be found.
    private func Filter(_ Options: [String: Any]?, _ Key: String) throws -> (Name: String, Filter: any ImageFilter)?
    {
        let Name = FilterOptionValues.Text(Options, Key, Default: DualRegionalConditional.NoFilter)
        guard !Name.isEmpty, Name != DualRegionalConditional.NoFilter else
        {
            return nil
        }
        guard Name != DualRegionalConditional.FilterName, Name != RegionalConditional.FilterName else
        {
            throw FilterException(Message: "Dual Regional Conditional cannot run a conditional filter inside itself.")
        }
        guard let Found = Server?.GetFilter(Name) else
        {
            throw FilterException(Message: "Dual Regional Conditional cannot find \(Name).")
        }
        return (Name, Found)
    }

    /// The options that start with a prefix, with the prefix removed, or `nil` if there are none.
    private func Inner(_ Options: [String: Any]?, _ Prefix: String) -> [String: Any]?
    {
        var Found = [String: Any]()
        for (Key, Value) in Options ?? [:] where Key.hasPrefix(Prefix)
        {
            Found[String(Key.dropFirst(Prefix.count))] = Value
        }
        return Found.isEmpty ? nil : Found
    }

    /// Runs one side's filter and reads its result, or returns `nil` when there is no filter or nothing for it to do.
    private func Run(_ Chosen: (Name: String, Filter: any ImageFilter)?, On Input: CGImage, Options: [String: Any]?, Wanted: Bool,
                     Width: Int, Height: Int) async throws -> [UInt8]?
    {
        guard let Chosen, Wanted else
        {
            return nil
        }
        try Task.checkCancellation()
        let Result = try await Chosen.Filter.ProcessImage(Input, Options)
        guard let Made = PixelBuffer.Bytes(Result, Width: Width, Height: Height) else
        {
            throw FilterException(Message: "Dual Regional Conditional cannot read the result of \(Chosen.Name).")
        }
        return Made
    }

    /// Chooses, for each pixel, the result of its side's filter, or the original where that side has no filter.
    /// - Parameter Original: 8-bit premultiplied RGBA of the input.
    /// - Parameter Above: The result of the filter for regions above the value, or `nil` to keep those regions as they were.
    /// - Parameter Below: The result of the filter for the other regions, or `nil` to keep them as they were.
    /// - Parameter Regions: The regions of the input.
    /// - Parameter IsAbove: For each region number, whether its mean is above the value.
    /// - Parameter ClearWhite: If set, white in a filter's result, to within this tolerance (0.0 to 1.0), is made transparent.
    static func Combine(Original: [UInt8], Above: [UInt8]?, Below: [UInt8]?, Regions: RegionMap, IsAbove: [Bool],
                        ClearWhite: Float? = nil) -> [UInt8]
    {
        var Result = Original
        for Index in 0 ..< Regions.Labels.count
        {
            let Region = Int(Regions.Labels[Index])
            guard Region >= 0,
                  let Filtered = IsAbove[Region] ? Above : Below else
            {
                continue
            }
            if let Tolerance = ClearWhite,
               RegionalConditional.IsWhite(Filtered, Index, Tolerance)
            {
                for Channel in 0 ..< 4
                {
                    Result[Index * 4 + Channel] = 0
                }
                continue
            }
            for Channel in 0 ..< 4
            {
                Result[Index * 4 + Channel] = Filtered[Index * 4 + Channel]
            }
        }
        return Result
    }
}
