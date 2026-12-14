//
//  ReliefShape.swift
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

/// The shapes the 3D Grid filter can draw in each cell. The raw values are what the filter's "SHAPE" option holds.
nonisolated enum ReliefShape: String, CaseIterable, Sendable
{
    case Blocks = "Blocks"
    case Spheres = "Spheres"
    case Cones = "Cones"
    /// Cones of one size, lifted to their heights instead of standing on the floor.
    case FloatingCones = "Floating Cones"
    case Pyramids = "Pyramids"
    /// Pyramids standing on the floor, cut off near the top and capped with a half ball.
    case DomedPyramids = "Domed Pyramids"
    case Cylinders = "Cylinders"
    /// Cylinders standing on the floor, each topped by a half ball.
    case DomedCylinders = "Domed Cylinders"
    /// Cylinders standing on the floor, each topped by a cone.
    case PointedCylinders = "Pointed Cylinders"
    case Rings = "Rings"
    case Squares = "Squares"
    /// Shown as "Extruded Circles". The raw value is older, and is kept so that saved settings and pipelines still work.
    case ExtrudedCircles = "Circles"
    case Triangles = "Triangles"
    case Diamonds = "Diamonds"
    case Hexagons = "Hexagons"
    case Stars = "Stars"
    /// Arrowheads turned to point along the color's hue.
    case HuePointers = "Hue Pointers"
    /// Lines joining neighboring cells.
    case Wireframe = "Wireframe"
    /// The wireframe with its cells filled in.
    case FilledWireframe = "Filled Wireframe"

    /// True if the shape is stretched from the floor up to its height. Other shapes keep their proportions and are lifted.
    var IsBar: Bool
    {
        switch self
        {
            case .Blocks, .Cones, .DomedCylinders, .PointedCylinders, .DomedPyramids, .Rings, .ExtrudedCircles, .Triangles, .Diamonds, .Hexagons, .Stars, .HuePointers:
                return true

            case .Spheres, .FloatingCones, .Pyramids, .Cylinders, .Squares, .Wireframe, .FilledWireframe:
                return false
        }
    }

    /// True if the shape is one continuous surface or net over the grid instead of a separate shape in each cell.
    var IsWireframe: Bool
    {
        self == .Wireframe || self == .FilledWireframe
    }
}
