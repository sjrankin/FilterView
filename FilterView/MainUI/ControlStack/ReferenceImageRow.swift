//
//  ReferenceImageRow.swift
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
import UniformTypeIdentifiers

/// The control for an `ImageHistogram` option: the name of the chosen reference image, a button to choose one, and one to clear it.
/// Choosing an image measures its histogram straight away and keeps only that (see `ReferenceHistogram`), so the file is not needed
/// again.
struct ReferenceImageRow: View
{
    let Title: String
    /// The option's value: empty, or a reference made by `ReferenceHistogram.Value`.
    let Value: String
    /// Called with the new value.
    let OnChoose: (String) -> Void
    @State private var Choosing = false
    @State private var IsMeasuring = false
    @State private var Problem: String? = nil

    var body: some View
    {
        let Name = ReferenceHistogram.Name(Value)
        VStack(alignment: .leading)
        {
            Text(Title)
            HStack
            {
                Text(Name ?? "No image chosen")
                    .foregroundStyle(Name == nil ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if IsMeasuring
                {
                    ProgressView()
                        .controlSize(.small)
                }
                Button("Choose Image…")
                {
                    Choosing = true
                }
                .help("Choose the image whose colors and tones this image takes on.")
                if Name != nil
                {
                    Button("Clear", systemImage: "xmark.circle")
                    {
                        Problem = nil
                        OnChoose("")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Stop using the reference image.")
                }
            }
            if let Problem
            {
                Text(Problem)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .fileImporter(isPresented: $Choosing, allowedContentTypes: [.image])
        {
            Result in
            guard case .success(let URL) = Result else
            {
                return
            }
            IsMeasuring = true
            Task
            {
                let Made = await ReferenceHistogram.Load(URL)
                IsMeasuring = false
                if let Made
                {
                    Problem = nil
                    OnChoose(Made)
                }
                else
                {
                    Problem = "“\(URL.lastPathComponent)” cannot be read as an image."
                }
            }
        }
    }
}
