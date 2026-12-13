//
//  ReliefTargets.swift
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

/// The textures a 3D picture of one size is drawn with. Live video keeps them from frame to frame.
nonisolated struct ReliefTargets
{
    /// Drawn into, several samples to the pixel.
    let Sampled: MTLTexture
    let Depth: MTLTexture
    let ShadowMap: MTLTexture
    /// Finished pictures. More than one, so the next can be drawn while the last is shown.
    let Outputs: [MTLTexture]
    let Width: Int
    let Height: Int
}
