//
//  ReliefPipelines.swift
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

import Metal

/// The compiled Metal states the 3D filters draw with.
struct ReliefPipelines
{
    /// Reduces the picture to one pixel for each cell.
    let Cells: MTLComputePipelineState
    /// Draws the separate shapes.
    let Draw: MTLRenderPipelineState
    /// Draws the wireframes.
    let Wire: MTLRenderPipelineState
    /// Records how near the separate shapes are to the light, for shadows.
    let DrawShadow: MTLRenderPipelineState
    /// The same for the filled wireframe.
    let WireShadow: MTLRenderPipelineState
}
