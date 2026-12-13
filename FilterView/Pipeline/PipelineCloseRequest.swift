//
//  PipelineCloseRequest.swift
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

/// A request for the Pipeline window to close, made by anything other than the window's own buttons: its close button, ⌘W, the
/// Pipeline toggle in the main window, or quitting. The window answers it by asking about unsaved changes first. Each request is new,
/// so asking twice is seen twice.
struct PipelineCloseRequest: Equatable
{
    let id = UUID()
    /// True to quit the app once the window has closed (the request came from quitting).
    var QuitAfter = false
}
