//
//  ImageLayersRow.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/1/26.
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
import UniformTypeIdentifiers

/// The control for an `ImageLayers` option: the images laid over the image being filtered, top first as in a layers panel, each with
/// how it is combined and how much of it shows, and a button to add more.
struct ImageLayersRow: View
{
    let Title: String
    /// The option's value: empty, or layers made by `ImageLayer.Value`.
    let Value: String
    /// Called with the new value.
    let OnChange: (String) -> Void
    @State private var Choosing = false
    @State private var Problem: String? = nil

    var body: some View
    {
        let Layers = ImageLayer.Read(Value)
        VStack(alignment: .leading)
        {
            HStack
            {
                Text(Title)
                Spacer()
                Button("Add Images…", systemImage: "plus")
                {
                    Choosing = true
                }
                .help("Choose images to lay over this one. Each is centered; the result is as large as the largest image.")
            }
            if Layers.isEmpty
            {
                Text("No images yet.")
                    .foregroundStyle(.secondary)
            }
            // Top first, as in a layers panel; the value keeps them bottom first, the order they are laid down.
            ForEach(Layers.indices.reversed(), id: \.self)
            {
                Index in
                ImageLayerRow(Layer: Layers[Index], IsTop: Index == Layers.count - 1, IsBottom: Index == 0)
                {
                    Edit in
                    OnChange(ImageLayer.Value(Edit.Applied(to: Layers, At: Index)))
                }
                Divider()
            }
            if let Problem
            {
                Text(Problem)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .fileImporter(isPresented: $Choosing, allowedContentTypes: [.image], allowsMultipleSelection: true)
        {
            Result in
            guard case .success(let Files) = Result else
            {
                return
            }
            var Added = Layers
            var Failed = [String]()
            for File in Files
            {
                if let Chosen = try? ChosenImage(File: File)
                {
                    Added.append(ImageLayer(Image: Chosen))
                }
                else
                {
                    Failed.append("“\(File.lastPathComponent)”")
                }
            }
            Problem = Failed.isEmpty ? nil : Failed.formatted(.list(type: .and)) + " cannot be used."
            if Added.count != Layers.count
            {
                OnChange(ImageLayer.Value(Added))
            }
        }
    }
}
