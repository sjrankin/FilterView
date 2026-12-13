//
//  ColorSorter.swift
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

/// Cuts an image into units of one size (blocks, lines, or single pixels), and puts the units in order of their dominant hue, saturation,
/// or brightness. The sorted units fill the grid left to right, top to bottom. Pixels past the last whole unit at the right and bottom
/// stay where they are, and are then left, cropped off, or turned gray.
nonisolated struct ColorSorter: Sendable
{
    /// What the units are sorted by.
    let Attribute: RegionAttributes
    /// True to sort from the highest value to the lowest.
    let Descending: Bool
    /// What happens to the pixels past the last whole unit.
    let Edges: ColorSortEdges

    /// The number of sort keys. Key 0 is kept for units without a value, such as gray units when sorting by hue.
    private static let KeyCount = 65536

    /// Makes a sorter from the options of a color sorting filter.
    /// - Parameter Options: "SORTBY" is `HUE` (default), `SATURATION`, or `BRIGHTNESS`. "ORDER" is `ASCENDING` (default) or `DESCENDING`.
    /// "EDGES" is `LEAVE` (default), `CROP`, or `GRAYSCALE`.
    init(Options: [String: Any]?)
    {
        let Name = FilterOptionValues.Text(Options, "SORTBY", Default: "HUE")
        Attribute = RegionAttributes(rawValue: Name) ?? .Hue
        Descending = FilterOptionValues.Text(Options, "ORDER", Default: "ASCENDING") == "DESCENDING"
        Edges = ColorSortEdges(rawValue: FilterOptionValues.Text(Options, "EDGES", Default: "LEAVE")) ?? .Leave
    }

    /// Sorts the units of an image.
    /// - Parameter Input: The image.
    /// - Parameter UnitWidth: Width of a unit in pixels. Limited to the image width.
    /// - Parameter UnitHeight: Height of a unit in pixels. Limited to the image height.
    /// - Returns: The sorted image. It is the same size, unless leftover edges are cropped off.
    /// - Throws: `FilterException` if the image cannot be read or made.
    func Sort(_ Input: CGImage, UnitWidth: Int, UnitHeight: Int) throws -> CGImage
    {
        let Width = Input.width
        let Height = Input.height
        guard let Pixels = PixelBuffer.Bytes(Input, Width: Width, Height: Height) else
        {
            throw FilterException(Message: "Color sort cannot read the image.")
        }
        let Sorted = try Sort(Pixels: Pixels, Width: Width, Height: Height, UnitWidth: UnitWidth, UnitHeight: UnitHeight)
        guard let Result = PixelBuffer.Image(Sorted, Width: Width, Height: Height) else
        {
            throw FilterException(Message: "Color sort cannot make its image.")
        }
        guard Edges == .Crop else
        {
            return Result
        }
        // The whole units start at the top left, so the leftovers are cut from the right and bottom.
        let Across = min(max(UnitWidth, 1), Width)
        let Down = min(max(UnitHeight, 1), Height)
        let Whole = CGRect(x: 0, y: 0, width: Width / Across * Across, height: Height / Down * Down)
        guard let Cropped = Result.cropping(to: Whole) else
        {
            throw FilterException(Message: "Color sort cannot crop its image.")
        }
        return Cropped
    }

    /// Sorts the units of 8-bit premultiplied RGBA pixels.
    /// - Returns: Pixels of the same size. Cropping is left to the caller.
    /// - Throws: `CancellationError` if the task is canceled.
    func Sort(Pixels: [UInt8], Width: Int, Height: Int, UnitWidth: Int, UnitHeight: Int) throws -> [UInt8]
    {
        let Across = min(max(UnitWidth, 1), Width)
        let Down = min(max(UnitHeight, 1), Height)
        let Columns = Width / Across
        let Count = Columns * (Height / Down)

        // A counting sort: it keeps units with equal keys in their original order, and stays quick with millions of pixels.
        var Keys = [UInt16](repeating: 0, count: Count)
        var Totals = [Int](repeating: 0, count: ColorSorter.KeyCount)
        for Unit in 0 ..< Count
        {
            if Unit.isMultiple(of: 4096)
            {
                try Task.checkCancellation()
            }
            let Key = SortKey(Pixels: Pixels, Width: Width, Left: Unit % Columns * Across, Top: Unit / Columns * Down,
                              Across: Across, Down: Down)
            Keys[Unit] = Key
            Totals[Int(Key)] += 1
        }
        // Where the first unit of each key goes.
        var Next = [Int](repeating: 0, count: ColorSorter.KeyCount)
        var Slot = 0
        for Step in 0 ..< ColorSorter.KeyCount
        {
            let Key = Descending ? ColorSorter.KeyCount - 1 - Step : Step
            Next[Key] = Slot
            Slot += Totals[Key]
        }

        var Result = Pixels
        for Unit in 0 ..< Count
        {
            if Unit.isMultiple(of: 4096)
            {
                try Task.checkCancellation()
            }
            let Target = Next[Int(Keys[Unit])]
            Next[Int(Keys[Unit])] += 1
            for Row in 0 ..< Down
            {
                let From = ((Unit / Columns * Down + Row) * Width + Unit % Columns * Across) * 4
                let To = ((Target / Columns * Down + Row) * Width + Target % Columns * Across) * 4
                for Byte in 0 ..< Across * 4
                {
                    Result[To + Byte] = Pixels[From + Byte]
                }
            }
        }
        if Edges == .Grayscale
        {
            for Y in 0 ..< Height
            {
                try Task.checkCancellation()
                // Below the last whole unit the whole row is left over; above it, only the part to the right.
                let First = Y < Height / Down * Down ? Columns * Across : 0
                for X in First ..< Width
                {
                    let Offset = (Y * Width + X) * 4
                    // The pixels are premultiplied, and so is their brightness, so alpha is left alone.
                    let Level = RegionAttributes.Brightness.Value(Red: Float(Result[Offset]) / 255,
                                                                  Green: Float(Result[Offset + 1]) / 255,
                                                                  Blue: Float(Result[Offset + 2]) / 255)
                    let Byte = UInt8(min(max(Level * 255 + 0.5, 0), 255))
                    Result[Offset] = Byte
                    Result[Offset + 1] = Byte
                    Result[Offset + 2] = Byte
                }
            }
        }
        return Result
    }

    /// The sort key of one unit: its dominant value, or 0 if it has none.
    private func SortKey(Pixels: [UInt8], Width: Int, Left: Int, Top: Int, Across: Int, Down: Int) -> UInt16
    {
        let Value: Float?
        if Across == 1 && Down == 1
        {
            Value = Measure(Pixels, (Top * Width + Left) * 4)?.Value
        }
        else
        {
            Value = DominantValue(Pixels: Pixels, Width: Width, Left: Left, Top: Top, Across: Across, Down: Down)
        }
        guard let Value else
        {
            return 0
        }
        return UInt16(1 + Int(min(max(Value, 0), 1) * Float(ColorSorter.KeyCount - 2)))
    }

    /// The most common value in a rectangle of pixels. Values are gathered into bins, and the average of the fullest bin is returned.
    /// - Returns: The value, 0.0 to 1.0, or `nil` if no pixel has one.
    private func DominantValue(Pixels: [UInt8], Width: Int, Left: Int, Top: Int, Across: Int, Down: Int) -> Float?
    {
        let BinCount = Attribute == .Hue ? 36 : 32
        var Weights = [Float](repeating: 0, count: BinCount)
        var Sums = [Float](repeating: 0, count: BinCount)
        for Y in Top ..< Top + Down
        {
            for X in Left ..< Left + Across
            {
                guard let Found = Measure(Pixels, (Y * Width + X) * 4) else
                {
                    continue
                }
                let Bin = min(Int(Found.Value * Float(BinCount)), BinCount - 1)
                Weights[Bin] += Found.Weight
                Sums[Bin] += Found.Value * Found.Weight
            }
        }
        guard let Heaviest = Weights.indices.max(by: {Weights[$0] < Weights[$1]}),
              Weights[Heaviest] > 0 else
        {
            return nil
        }
        return Sums[Heaviest] / Weights[Heaviest]
    }

    /// The value of one pixel, and how much it counts toward the dominant value. Vivid, bright pixels count for more in a hue.
    /// - Returns: `nil` for a fully transparent pixel, and for a gray pixel when sorting by hue.
    private func Measure(_ Pixels: [UInt8], _ Offset: Int) -> (Value: Float, Weight: Float)?
    {
        let Alpha = Float(Pixels[Offset + 3]) / 255
        guard Alpha > 0 else
        {
            return nil
        }
        let Red = min(Float(Pixels[Offset]) / 255 / Alpha, 1)
        let Green = min(Float(Pixels[Offset + 1]) / 255 / Alpha, 1)
        let Blue = min(Float(Pixels[Offset + 2]) / 255 / Alpha, 1)
        var Weight = Alpha
        if Attribute == .Hue
        {
            let Highest = max(Red, Green, Blue)
            let Chroma = Highest - min(Red, Green, Blue)
            guard Chroma > 0 else
            {
                return nil
            }
            Weight *= Chroma
        }
        return (Attribute.Value(Red: Red, Green: Green, Blue: Blue), Weight)
    }
}
