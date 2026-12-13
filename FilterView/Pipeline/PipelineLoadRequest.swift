//
//  PipelineLoadRequest.swift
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

/// A request to open a saved pipeline in the Pipeline window while it is already open (Edit in Pipeline Window). The window answers
/// it by asking about unsaved changes first, since the saved pipeline replaces the one it holds. Each request is new, so asking for
/// the same pipeline twice is seen twice.
struct PipelineLoadRequest: Equatable
{
    let id = UUID()
    /// The saved pipeline to open.
    var Pipeline: SavedPipeline
    /// The file it is in.
    var URL: URL?

    /// The pipeline's name, for the question asked about unsaved changes.
    var Name: String
    {
        Pipeline.Name.isEmpty ? "the pipeline" : "“\(Pipeline.Name)”"
    }
}
