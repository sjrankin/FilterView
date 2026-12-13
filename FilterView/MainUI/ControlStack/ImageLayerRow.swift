//
//  ImageLayerRow.swift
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

/// One image in an `ImageLayersRow`: its name, how it is combined with what is under it, how much of it shows, and buttons to move or
/// remove it.
struct ImageLayerRow: View
{
    let Layer: ImageLayer
    /// True for the top image, which cannot move up.
    let IsTop: Bool
    /// True for the bottom image, which cannot move down.
    let IsBottom: Bool
    /// Called with what the user did.
    let OnEdit: (ImageLayerEdits) -> Void

    var body: some View
    {
        VStack(alignment: .leading)
        {
            HStack
            {
                Text(Layer.Image.Name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Move Up", systemImage: "chevron.up")
                {
                    OnEdit(.MoveUp)
                }
                .disabled(IsTop)
                .help("Lay this image over the one above it.")
                Button("Move Down", systemImage: "chevron.down")
                {
                    OnEdit(.MoveDown)
                }
                .disabled(IsBottom)
                .help("Lay this image under the one below it.")
                Button("Remove", systemImage: "trash")
                {
                    OnEdit(.Remove)
                }
                .help("Stop using this image.")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            Picker("Mode", selection: Binding(get: {Layer.MergeMode}, set: {OnEdit(.Mode($0))}))
            {
                ForEach(MergeModes.allCases)
                {
                    Mode in
                    Text(Mode.Title).tag(Mode)
                }
            }
            HStack
            {
                Text("Amount")
                Slider(value: Binding(get: {Layer.Amount}, set: {OnEdit(.Amount(($0 * 100).rounded() / 100))}), in: 0 ... 1)
                Text(Layer.Amount, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .frame(minWidth: 40, alignment: .trailing)
            }
        }
    }
}
