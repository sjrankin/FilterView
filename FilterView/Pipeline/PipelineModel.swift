//
//  PipelineModel.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 11/2/26.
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

import SwiftUI
import CoreGraphics

/// A graph of filters run on an image (or on every frame of live video), keeping the image after each one.
///
/// Stage 0 is the original image. Every other stage takes one image (or, for a merge, two) from earlier stages. Most of the time
/// the stages are one line, each taking the one before; `Diverge` hangs a new line under a stage and `Merge` joins one line into
/// another. A stage can never depend on a stage that depends on it, so the graph has no loops.
/// The model only holds the stages; the Pipeline window (macOS) shows them.
@Observable @MainActor
final class PipelineModel
{
    /// True while the Pipeline window is open. Set by the window. `Add` does nothing when it is false.
    var IsOpen = false
    /// The filter chosen in the main window. "Use Selected Filter" puts it on a stage. Kept up to date by the main UI.
    var SelectedFilter: FilterSelection? = nil
    /// Runs the filters. Set by the main UI.
    @ObservationIgnored var Server: FilterServer? = nil
    /// Called with the final image when the user sends it back to be the main image. Set by the main UI.
    @ObservationIgnored var UseAsSource: ((CGImage) -> Void)? = nil
    /// The main image that came from this pipeline's own final image. The pipeline keeps its original image and filters instead of
    /// starting over from it. Cleared when the pipeline is reset.
    @ObservationIgnored var IgnoredSourceID: UUID? = nil
    /// The stages. Changed by this model's own extensions only.
    var Stages = [Stage(id: 0, Kind: .Original)]
    var NextID = 1
    /// Stages whose images must be made again (with everything after them).
    var Dirty = Set<Int>()
    var IsComputing = false
    /// The name of the saved pipeline being edited. `nil` for a pipeline that has not been saved or loaded.
    var CurrentName: String? = nil
    /// The file the pipeline was loaded from or last saved to. Saving over it is allowed; saving over any other file is not.
    var CurrentURL: URL? = nil
    /// The pipeline as it was when the window opened or it was last loaded or saved, which Cancel goes back to. See `MarkBaseline`.
    var Baseline = SavedPipeline(Name: "", Stages: [], FinalStage: 0)
    var BaselineName: String? = nil
    var BaselineURL: URL? = nil
    /// Something the user needs to be told, such as why a pipeline could not be added. Shown in the main window.
    var Problem: String? = nil
    /// Set to ask the Pipeline window to close; it asks about unsaved changes first, and clears this. See `RequestClose`.
    var CloseRequest: PipelineCloseRequest? = nil

    /// Asks the Pipeline window to close. If the pipeline has changes that are not saved, the window asks whether to save them, and
    /// the user can also keep editing.
    /// - Parameter QuitAfter: True to quit the app once the window has closed.
    func RequestClose(QuitAfter: Bool = false)
    {
        CloseRequest = PipelineCloseRequest(QuitAfter: QuitAfter)
    }

    /// Set to ask the open Pipeline window to open a saved pipeline in place of the one it holds; it asks about unsaved changes
    /// first, and clears this. See `RequestLoad`.
    var LoadRequest: PipelineLoadRequest? = nil

    /// Asks the open Pipeline window to open a saved pipeline. If the pipeline it holds has changes that are not saved, the window
    /// asks whether to save them first, and the user can also cancel.
    /// - Parameter Saved: The saved pipeline.
    /// - Parameter URL: The file it is in.
    func RequestLoad(_ Saved: SavedPipeline, From URL: URL?)
    {
        LoadRequest = PipelineLoadRequest(Pipeline: Saved, URL: URL)
    }
}
