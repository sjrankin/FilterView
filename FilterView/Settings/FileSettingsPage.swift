//
//  FileSettingsPage.swift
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

import SwiftUI

/// The settings of how files are read.
struct FileSettingsPage: View
{
    @Bindable var Settings: AppSettings

    var body: some View
    {
        Form
        {
            Section("SVG Files")
            {
                if SVGImageLoader.IsAvailable
                {
                    Picker("Load SVG At", selection: $Settings.SVGRenderSize)
                    {
                        ForEach([512, 1024, 2048, 4096], id: \.self)
                        {
                            Text("\($0) pixels").tag($0)
                        }
                    }
                    Text("An SVG is a drawing, not a grid of pixels, so it is drawn at this size (its longest side) when it is loaded.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                else
                {
                    Text("SVG files cannot be loaded on this device.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}

#Preview
{
    FileSettingsPage(Settings: AppSettings())
}
