//
//  PictureContainer.swift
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

import SwiftUI

/// Holds the picture in the image area: with the 3D view's controls for a 3D filter, and otherwise zoomable.
struct PictureContainer<Content: View>: View
{
    /// True if the picture is drawn by a 3D filter.
    var IsRelief: Bool
    var Source: Image?
    var SourceID: UUID
    var LiveSize: CGSize? = nil
    var LiveFrame: Image? = nil
    var OnFlight: (String?) -> Void = { _ in }
    var Options: [String: String]?
    var RenderedCount: Int
    var OnPose: ([String: String]) -> Void
    var Screen: ReliefLiveScreen? = nil
    var OnMovie: (URL) -> Void = { _ in }
    @ViewBuilder var Inner: () -> Content

    var body: some View
    {
        if IsRelief
        {
            ReliefViewport(Source: Source, SourceID: SourceID, LiveSize: LiveSize, LiveFrame: LiveFrame, OnFlight: OnFlight,
                           Options: Options, RenderedCount: RenderedCount, OnPose: OnPose,
                           Screen: Screen, OnMovie: OnMovie, Inner: Inner)
        }
        else
        {
            ZoomableContainer(Inner: Inner)
        }
    }
}
