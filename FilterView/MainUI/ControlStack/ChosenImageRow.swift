//
//  ChosenImageRow.swift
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

/// The control for an `Image` option: the name of the chosen image, a button to choose one, and one to clear it.
struct ChosenImageRow: View
{
    let Title: String
    /// The option's value: empty, or an image made by `ChosenImage.Value`.
    let Value: String
    /// What is used while no image is chosen, shown in its place.
    var Placeholder = "The image being filtered"
    /// Called with the new value.
    let OnChoose: (String) -> Void
    @State private var Choosing = false
    @State private var Problem: String? = nil

    var body: some View
    {
        let Chosen = ChosenImage.Read(Value)
        VStack(alignment: .leading)
        {
            HStack
            {
                Text(Title)
                    .lineLimit(1)
                    .frame(width: 64, alignment: .leading)
                Text(Chosen?.Name ?? Placeholder)
                    .foregroundStyle(Chosen == nil ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Choose…")
                {
                    Choosing = true
                }
                .help("Choose the image for \(Title.lowercased()).")
                if Chosen != nil
                {
                    Button("Clear", systemImage: "xmark.circle")
                    {
                        Problem = nil
                        OnChoose("")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Stop using this image.")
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
            guard case .success(let File) = Result else
            {
                return
            }
            do
            {
                OnChoose(try ChosenImage(File: File).Value)
                Problem = nil
            }
            catch
            {
                Problem = "“\(File.lastPathComponent)” cannot be used: \(error.localizedDescription)"
            }
        }
    }
}
