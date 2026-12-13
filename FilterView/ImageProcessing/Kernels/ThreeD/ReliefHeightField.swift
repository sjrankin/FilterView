//
//  ReliefHeightField.swift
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

import Foundation
import simd

/// A smoothed copy of the heights of the grid's shapes, used to fly the tour over them. As in BumpCamG.
nonisolated struct ReliefHeightField: Sendable
{
    /// The tour's route is chosen among this many parts of the picture across and down.
    static let RegionColumns = 4
    static let RegionRows = 3
    /// How far around the camera, in scene units, no shape may reach it.
    static let ClearanceRadius: Float = 0.7

    let Columns: Int
    let Rows: Int
    let CellSize: Float
    /// Heights blurred, so that the camera glides rather than jitters.
    private var Smoothed: [Float]
    /// The highest shape within `ClearanceRadius` of each cell.
    private let Clearance: [Float]

    /// - Parameter Heights: The top of the shape in each cell, row by row from the top of the picture.
    init(Columns: Int, Rows: Int, CellSize: Float, Heights: [Float])
    {
        self.Columns = Columns
        self.Rows = Rows
        self.CellSize = CellSize
        Clearance = ReliefHeightField.Highest(Heights, Columns: Columns, Rows: Rows,
                                              Radius: Int((ReliefHeightField.ClearanceRadius / CellSize).rounded(.up)))
        Smoothed = Heights
        for _ in 0 ..< 2
        {
            Blur()
        }
    }

    /// The field of the shapes drawn for cells of these colors.
    init(Grid: ReliefGrid, Colors: [SIMD3<Float>], Settings: ReliefSettings)
    {
        self.init(Columns: Grid.Columns, Rows: Grid.Rows, CellSize: Grid.CellSize,
                  Heights: Colors.map{ReliefHeightField.Top($0, Settings: Settings, CellSize: Grid.CellSize)})
    }

    /// The top of the shape drawn for a cell of a color. The same rules as the shader.
    static func Top(_ Color: SIMD3<Float>, Settings: ReliefSettings, CellSize: Float) -> Float
    {
        var C = Color
        switch Settings.ColorMode.ShaderCode
        {
            case 1:
                C = SIMD3(repeating: simd_dot(C, SIMD3(0.299, 0.587, 0.114)))

            case 2:
                let Levels = Float(Settings.Levels)
                C = SIMD3((C.x * Levels + 0.5).rounded(.down), (C.y * Levels + 0.5).rounded(.down),
                          (C.z * Levels + 0.5).rounded(.down)) / Levels

            default:
                break
        }
        let High = C.max()
        let Spread = High - C.min()
        var Height: Float = 0
        if Settings.HeightMode != .None
        {
            var Value: Float = 0
            switch Settings.HeightMode
            {
                case .None: break
                // Sound can raise any cell to the full height, so the tour flies over that.
                case .Sound: Value = 1
                case .Brightness: Value = simd_dot(C, SIMD3(0.299, 0.587, 0.114))
                case .Red: Value = C.x
                case .Green: Value = C.y
                case .Blue: Value = C.z
                case .Saturation: Value = High > 0 ? Spread / High : 0
                case .Colorfulness: Value = Spread
                case .Hue:
                    if Spread > 0
                    {
                        let Sector = High == C.x ? (C.y - C.z) / Spread
                            : High == C.y ? 2 + (C.z - C.x) / Spread : 4 + (C.x - C.y) / Spread
                        Value = (Sector < 0 ? Sector + 6 : Sector) / 6
                    }
            }
            Value = min(max(Value, 0), 1)
            Height = (Settings.InvertHeight && Settings.HeightMode != .Sound ? 1 - Value : Value) * Settings.HeightAmount
        }
        // Bars stand on the floor; other shapes are centered at their height.
        return Settings.Shape.IsBar ? max(Height, CellSize * 0.1) : Height + CellSize * Settings.ShapeSize * 0.5
    }

    /// Half the width and height of the grid between the middles of its outer cells.
    var HalfExtent: SIMD2<Float>
    {
        SIMD2(Float(Columns - 1), Float(Rows - 1)) * CellSize * 0.5
    }

    /// The smoothed height at a place in the plane of the grid.
    func Height(At Place: SIMD2<Float>) -> Float
    {
        let Across = min(max(Place.x / CellSize + Float(Columns - 1) * 0.5, 0), Float(Columns - 1))
        let Down = min(max(Float(Rows - 1) * 0.5 - Place.y / CellSize, 0), Float(Rows - 1))
        let X0 = Int(Across)
        let Y0 = Int(Down)
        let X1 = min(X0 + 1, Columns - 1)
        let Y1 = min(Y0 + 1, Rows - 1)
        let ShareX = Across - Float(X0)
        let Upper = simd_mix(Smoothed[Y0 * Columns + X0], Smoothed[Y0 * Columns + X1], ShareX)
        let Lower = simd_mix(Smoothed[Y1 * Columns + X0], Smoothed[Y1 * Columns + X1], ShareX)
        return simd_mix(Upper, Lower, Down - Float(Y0))
    }

    /// The height the camera must stay above at a place: the top of the tallest shape near it, not smoothed.
    func Clearance(At Place: SIMD2<Float>) -> Float
    {
        let X = min(max(Int((Place.x / CellSize + Float(Columns - 1) * 0.5).rounded()), 0), Columns - 1)
        let Y = min(max(Int((Float(Rows - 1) * 0.5 - Place.y / CellSize).rounded()), 0), Rows - 1)
        return Clearance[Y * Columns + X]
    }

    /// The highest (or lowest) of a few random places in a region.
    func BestSpot(Region: Int, WantHigh: Bool, Using Generator: inout some RandomNumberGenerator) -> SIMD2<Float>
    {
        let Half = HalfExtent * 0.9
        let Size = Half * 2 / SIMD2(Float(ReliefHeightField.RegionColumns), Float(ReliefHeightField.RegionRows))
        let Origin = -Half + SIMD2(Float(Region % ReliefHeightField.RegionColumns),
                                   Float(Region / ReliefHeightField.RegionColumns)) * Size
        var Best = Origin + Size * 0.5
        var BestHeight: Float = WantHigh ? -.infinity : .infinity
        for _ in 0 ..< 10
        {
            let Spot = Origin + SIMD2(Float.random(in: 0 ... 1, using: &Generator),
                                      Float.random(in: 0 ... 1, using: &Generator)) * Size
            let Found = Height(At: Spot)
            if WantHigh ? Found > BestHeight : Found < BestHeight
            {
                Best = Spot
                BestHeight = Found
            }
        }
        return Best
    }

    /// Each cell's highest value within `Radius` cells across and down.
    private static func Highest(_ Source: [Float], Columns: Int, Rows: Int, Radius: Int) -> [Float]
    {
        var Across = Source
        for Y in 0 ..< Rows
        {
            for X in 0 ..< Columns
            {
                var Top = -Float.infinity
                for K in max(X - Radius, 0) ... min(X + Radius, Columns - 1)
                {
                    Top = max(Top, Source[Y * Columns + K])
                }
                Across[Y * Columns + X] = Top
            }
        }
        var Out = Across
        for X in 0 ..< Columns
        {
            for Y in 0 ..< Rows
            {
                var Top = -Float.infinity
                for K in max(Y - Radius, 0) ... min(Y + Radius, Rows - 1)
                {
                    Top = max(Top, Across[K * Columns + X])
                }
                Out[Y * Columns + X] = Top
            }
        }
        return Out
    }

    /// Averages each value with its neighbors.
    private mutating func Blur()
    {
        var Out = Smoothed
        for Y in 0 ..< Rows
        {
            for X in 0 ..< Columns
            {
                var Total: Float = 0
                var Count: Float = 0
                for NY in max(Y - 1, 0) ... min(Y + 1, Rows - 1)
                {
                    for NX in max(X - 1, 0) ... min(X + 1, Columns - 1)
                    {
                        Total += Smoothed[NY * Columns + NX]
                        Count += 1
                    }
                }
                Out[Y * Columns + X] = Total / Count
            }
        }
        Smoothed = Out
    }
}
