//
//  FilterSelection.swift
//  FilterView
//
//  Created by Stuart Rankin on 10/29/26.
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

/// A filter chosen in the UI together with the options that go with it. Several tree entries can share one filter
/// (such as the channel swaps) and differ only in their options, so the name alone is not enough.
struct FilterSelection: Hashable, Sendable
{
    /// Registered name of the filter.
    let Filter: String

    /// Options for the filter. `nil` if it takes none.
    let Options: [String: String]?

    /// The label of the tree entry that was chosen, such as "Mirror". Unlike `Filter`, it tells entries that share
    /// a filter apart.
    let DisplayName: String

    /// The options the user can change for this entry. Their current values are in `Options`.
    let Parameters: [FilterParameter]

    /// True if a parameter applies with the options as they are now. A parameter with no condition always does. One that depends on another
    /// parameter applies while that parameter has one of the listed values, or, if it has no value yet, its default.
    /// - Parameter Parameter: One of this selection's parameters.
    func IsEnabled(_ Parameter: FilterParameter) -> Bool
    {
        guard let Condition = Parameter.EnabledWhen else
        {
            return true
        }
        let Current = Options?[Condition.Key] ?? Parameters.first{$0.Key == Condition.Key}?.Default
        return Condition.Values.contains(Current ?? "")
    }

    /// True if this selection runs a saved pipeline instead of a single filter.
    var IsPipeline: Bool
    {
        Filter == SavedPipelineFilter.FilterName
    }

    /// The other options that change along with one, by the choices' `Sets`. Options that already have the right value are left out.
    /// - Parameter Key: The option the user changed.
    /// - Parameter Value: Its new value.
    func LinkedChanges(Key: String, Value: String) -> [String: String]
    {
        var After = Options ?? [:]
        After[Key] = Value
        var Changes = [String: String]()
        let Now = {(Name: String) in After[Name] ?? Parameters.first{$0.Key == Name}?.Default ?? ""}
        // A choice with presets was picked.
        if let Sets = Parameters.first(where: {$0.Key == Key})?.Choices?.first(where: {$0.Value == Value})?.Sets
        {
            for (Name, Preset) in Sets where !FilterSelection.Same(Now(Name), Preset)
            {
                Changes[Name] = Preset
            }
            return Changes
        }
        // A value that presets set was changed by itself.
        for Parameter in Parameters
        {
            guard let Choices = Parameter.Choices,
                  Choices.contains(where: {$0.Sets?[Key] != nil}) else
            {
                continue
            }
            let Matching = Choices.first
            {
                $0.Sets?.allSatisfy{FilterSelection.Same(Now($0.key), $0.value)} ?? false
            } ?? Choices.first{$0.Sets == nil}
            if let Matching,
               Matching.Value != Now(Parameter.Key)
            {
                Changes[Parameter.Key] = Matching.Value
            }
        }
        return Changes
    }

    /// True if two option values mean the same, comparing numbers as numbers.
    private static func Same(_ First: String, _ Second: String) -> Bool
    {
        if let A = Double(First),
           let B = Double(Second)
        {
            return abs(A - B) < 0.0001
        }
        return First == Second
    }

    /// The same selection with one option changed, along with any options linked to it.
    func Updating(Key: String, Value: String) -> FilterSelection
    {
        var Changed = Options ?? [:]
        Changed.merge(LinkedChanges(Key: Key, Value: Value)){_, New in New}
        Changed[Key] = Value
        return FilterSelection(Filter: Filter, Options: Changed, DisplayName: DisplayName, Parameters: Parameters)
    }

    /// This selection with the options the filter tree offers now. Options the selection already has keep their values; options it lacks
    /// (added to the filter after it was saved) get their defaults. A selection the tree does not know is returned as it is.
    func RefreshedFromTree() -> FilterSelection
    {
        guard !IsPipeline,
              let Current = FilterTreeLoader.CurrentParameters(Filter: Filter, DisplayName: DisplayName),
              Current != Parameters else
        {
            return self
        }
        var Merged = Options ?? [:]
        for Parameter in Current where Merged[Parameter.Key] == nil
        {
            Merged[Parameter.Key] = Parameter.Default
        }
        return FilterSelection(Filter: Filter, Options: Merged, DisplayName: DisplayName, Parameters: Current)
    }
}
