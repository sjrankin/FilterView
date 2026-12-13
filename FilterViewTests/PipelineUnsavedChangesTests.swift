//
//  PipelineUnsavedChangesTests.swift
//  FilterViewTests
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

import Testing
import Foundation
@testable import FilterView

/// Every kind of edit in the Pipeline window counts as an unsaved change, so closing the window asks about it.
@MainActor
struct PipelineUnsavedChangesTests
{
    /// A model with the window "open", two filters, and that state marked as saved.
    private func MakeModel() async -> PipelineModel
    {
        let Model = PipelineModel()
        Model.IsOpen = true
        await Model.Refresh(Original: TestSupport.MakeImage())
        await Model.Add(TestSupport.MakeSelection(Amount: "1"))
        await Model.Add(TestSupport.MakeSelection(Amount: "2"))
        Model.MarkBaseline()
        return Model
    }

    @Test func ANewlyMarkedPipelineHasNoChanges() async
    {
        let Model = await MakeModel()
        #expect(!Model.HasUnsavedChanges)
    }

    @Test func ChangingAStagesOptionsIsAnUnsavedChange() async
    {
        let Model = await MakeModel()
        Model.UpdateOptions(1, To: TestSupport.MakeSelection(Amount: "9"))
        #expect(Model.HasUnsavedChanges)
    }

    @Test func AddingDeletingSkippingAndBranchingAreUnsavedChanges() async
    {
        var Model = await MakeModel()
        await Model.Add(TestSupport.MakeSelection(Amount: "3"))
        #expect(Model.HasUnsavedChanges, "adding a stage")

        Model = await MakeModel()
        Model.Delete(2)
        #expect(Model.HasUnsavedChanges, "deleting a stage")

        Model = await MakeModel()
        Model.Skip(1)
        #expect(Model.HasUnsavedChanges, "skipping a stage")

        Model = await MakeModel()
        Model.Diverge(1)
        #expect(Model.HasUnsavedChanges, "branching")
    }

    @Test func ChangingAMergeIsAnUnsavedChange() async
    {
        let Model = await MakeModel()
        Model.Diverge(1)
        guard let Branch = Model.Stages.last?.id else
        {
            Issue.record("No branch was made")
            return
        }
        Model.Merge(From: Branch, With: 2, Mode: .Mix, Amount: 0.5)
        guard let MergeStage = Model.Stages.first(where: {$0.Kind == .Merge})?.id else
        {
            Issue.record("No merge was made")
            return
        }
        Model.MarkBaseline()
        Model.UpdateMerge(MergeStage, Mode: .Multiply, Amount: 0.5)
        #expect(Model.HasUnsavedChanges)
    }

    @Test func SavingClearsTheChanges() async throws
    {
        let Made = try TestSupport.MakeLibrary()
        let Model = await MakeModel()
        Model.UpdateOptions(1, To: TestSupport.MakeSelection(Amount: "9"))
        try Model.Save(Name: "Edited", Directory: nil, Library: Made.Library)
        #expect(!Model.HasUnsavedChanges)
    }

    @Test func DiscardingGoesBackToTheSavedPipeline() async
    {
        let Model = await MakeModel()
        Model.UpdateOptions(1, To: TestSupport.MakeSelection(Amount: "9"))
        await Model.DiscardChanges()
        #expect(!Model.HasUnsavedChanges)
        #expect(Model.Stages[1].Selection?.Options?["AMOUNT"] == "1")
    }

    @Test func AskingToOpenASavedPipelineCarriesItForTheWindowToConfirm() async
    {
        let Model = await MakeModel()
        let Other = Model.Snapshot(Name: "Other")
        Model.UpdateOptions(1, To: TestSupport.MakeSelection(Amount: "9"))
        Model.RequestLoad(Other, From: nil)
        // Nothing is replaced until the window has asked; the edit is still there and still unsaved.
        #expect(Model.LoadRequest?.Pipeline == Other)
        #expect(Model.LoadRequest?.Name == "“Other”")
        #expect(Model.HasUnsavedChanges)
        #expect(Model.Stages[1].Selection?.Options?["AMOUNT"] == "9")
        let First = Model.LoadRequest
        Model.RequestLoad(Other, From: nil)
        #expect(Model.LoadRequest != First, "asking again for the same pipeline is a new request")
    }

    @Test func EachCloseRequestIsNewAndSaysWhetherToQuit() async
    {
        let Model = await MakeModel()
        Model.RequestClose()
        let First = Model.CloseRequest
        #expect(First?.QuitAfter == false)
        Model.RequestClose(QuitAfter: true)
        #expect(Model.CloseRequest?.QuitAfter == true)
        #expect(Model.CloseRequest != First)
    }
}
