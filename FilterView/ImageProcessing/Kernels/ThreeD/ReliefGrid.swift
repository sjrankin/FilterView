//
//  ReliefGrid.swift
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

/// How a picture is divided into cells for the 3D filters, and how large the cells are in the scene. The scene is always
/// `SceneWidth` units wide; its height follows the picture's shape.
nonisolated struct ReliefGrid: Sendable, Equatable
{
    /// Width of the whole grid in scene units.
    static let SceneWidth: Float = 16

    let Columns: Int
    let Rows: Int

    /// - Parameter Columns: Cells across, at least 2.
    /// - Parameter Width: Width of the picture in pixels.
    /// - Parameter Height: Height of the picture in pixels.
    init(Columns: Int, Width: Int, Height: Int)
    {
        self.Columns = max(Columns, 2)
        let Aspect = Double(max(Width, 1)) / Double(max(Height, 1))
        Rows = max(Int((Double(self.Columns) / Aspect).rounded()), 1)
    }

    /// Number of cells.
    var Count: Int
    {
        Columns * Rows
    }

    /// Side of a cell in scene units.
    var CellSize: Float
    {
        ReliefGrid.SceneWidth / Float(Columns)
    }

    /// Width and height of the grid in scene units.
    var SceneSize: SIMD2<Float>
    {
        SIMD2(ReliefGrid.SceneWidth, Float(Rows) * CellSize)
    }
}
