//
//  ReliefScene.swift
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
import Metal

/// A picture reduced to one color for each cell of the grid, ready to be drawn from any viewpoint.
nonisolated struct ReliefScene
{
    let Grid: ReliefGrid
    /// One pixel for each cell, the top row first.
    let Cells: MTLTexture
    /// Size of the picture it was made from.
    let Width: Int
    let Height: Int

    /// The cells' colors, row by row.
    func Colors() -> [SIMD3<Float>]
    {
        var Bytes = [UInt8](repeating: 0, count: Grid.Count * 4)
        Cells.getBytes(&Bytes, bytesPerRow: Grid.Columns * 4, from: MTLRegionMake2D(0, 0, Grid.Columns, Grid.Rows), mipmapLevel: 0)
        return (0 ..< Grid.Count).map
        {
            SIMD3(Float(Bytes[$0 * 4]), Float(Bytes[$0 * 4 + 1]), Float(Bytes[$0 * 4 + 2])) / 255
        }
    }
}
