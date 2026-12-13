//
//  SourceOptionsMenu.swift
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

/// The choices about where pictures come from: the camera, mirroring and flipping, and the demo pattern.
struct SourceOptionsMenu: View
{
    /// False while flipping does not apply (batch mode).
    var CanFlip: Bool
    /// False while the camera cannot be changed (recording).
    var CanChooseCamera: Bool
    var OnDemo: () -> Void

    var body: some View
    {
        @Bindable var Settings = AppSettings.Shared
        Menu("Source Options", systemImage: "slider.horizontal.3")
        {
            Picker("Camera", selection: $Settings.CameraID)
            {
                Text("Automatic").tag("")
                ForEach(CameraDevices.Shared.Choices)
                {
                    Text($0.Name).tag($0.id)
                }
            }
            .disabled(!CanChooseCamera)
            Toggle("Mirror Camera", isOn: $Settings.MirrorCamera)
            Toggle("Flip Vertically", isOn: $Settings.FlipVertical)
                .disabled(!CanFlip)
            Divider()
            Button("Use Demo Pattern", systemImage: "paintpalette", action: OnDemo)
        }
        .labelStyle(.iconOnly)
        .fixedSize()
        .help("Camera, mirroring, flipping, and the demo pattern")
    }
}
